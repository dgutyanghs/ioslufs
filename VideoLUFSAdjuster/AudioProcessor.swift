import Foundation
import AVFoundation
import Accelerate

class AudioProcessor {
    
    func adjustVideoLUFS(inputURL: URL, targetLUFS: Float, completion: @escaping (Result<URL, Error>) -> Void) {
        let outputURL = createOutputURL()
        
        // 使用改进的AVFoundation实现LUFS调节
        DispatchQueue.global(qos: .userInitiated).async {
            self.processVideoWithAVFoundation(
                inputURL: inputURL,
                outputURL: outputURL,
                targetLUFS: targetLUFS,
                completion: completion
            )
        }
    }
    
    private func processVideoWithAVFoundation(inputURL: URL, outputURL: URL, targetLUFS: Float, completion: @escaping (Result<URL, Error>) -> Void) {
        // 第一步：分析当前视频的LUFS值
        analyzeLUFSWithAVFoundation(inputURL: inputURL) { [weak self] result in
            guard let self = self else { return }
            
            switch result {
            case .success(let currentLUFS):
                // 第二步：计算需要的增益调整
                let gainAdjustment = targetLUFS - currentLUFS
                
                // 限制增益调整范围，避免过度放大或衰减
                let clampedGain = max(-30.0, min(20.0, gainAdjustment))
                
                // 第三步：应用音频增益并重新编码视频
                self.applyAudioGainWithAVFoundation(
                    inputURL: inputURL,
                    outputURL: outputURL,
                    gainDB: clampedGain,
                    completion: completion
                )
                
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    private func analyzeLUFSWithAVFoundation(inputURL: URL, completion: @escaping (Result<Float, Error>) -> Void) {
        let asset = AVAsset(url: inputURL)
        let audioTracks = asset.tracks(withMediaType: .audio)
        
        guard let audioTrack = audioTracks.first else {
            completion(.failure(AudioProcessingError.noAudioTrack))
            return
        }
        
        do {
            let assetReader = try AVAssetReader(asset: asset)
            let audioReaderOutput = AVAssetReaderTrackOutput(
                track: audioTrack,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVLinearPCMBitDepthKey: 32,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsFloatKey: true,
                    AVLinearPCMIsNonInterleaved: false,
                    AVSampleRateKey: 48000
                ]
            )
            
            assetReader.add(audioReaderOutput)
            assetReader.startReading()
            
            var audioSamples: [Float] = []
            let sampleRate: Float = 48000.0
            
            while assetReader.status == .reading {
                guard let sampleBuffer = audioReaderOutput.copyNextSampleBuffer() else { break }
                
                guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
                
                let length = CMBlockBufferGetDataLength(blockBuffer)
                let sampleCount = length / MemoryLayout<Float>.size
                
                let samples = UnsafeMutablePointer<Float>.allocate(capacity: sampleCount)
                defer { samples.deallocate() }
                
                CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: samples)
                
                // 添加样本到数组
                for i in 0..<sampleCount {
                    audioSamples.append(samples[i])
                }
            }
            
            // 计算LUFS值
            let lufsValue = calculateLUFS(samples: audioSamples, sampleRate: sampleRate)
            completion(.success(lufsValue))
            
        } catch {
            completion(.failure(error))
        }
    }
    
    private func calculateLUFS(samples: [Float], sampleRate: Float) -> Float {
        guard !samples.isEmpty else { return -70.0 }
        
        // 简化的LUFS计算
        // 实际的LUFS需要K权重滤波器，这里使用简化的RMS计算
        
        // 应用高通滤波器（简化版本）
        let filteredSamples = applyHighPassFilter(samples: samples, sampleRate: sampleRate)
        
        // 计算400ms块的响度
        let blockSize = Int(sampleRate * 0.4) // 400ms
        var blockLoudness: [Float] = []
        
        for i in stride(from: 0, to: filteredSamples.count - blockSize, by: blockSize / 4) {
            let blockEnd = min(i + blockSize, filteredSamples.count)
            let block = Array(filteredSamples[i..<blockEnd])
            
            // 计算块的均方根
            let sumOfSquares = block.reduce(0) { $0 + $1 * $1 }
            let rms = sqrt(sumOfSquares / Float(block.count))
            
            if rms > 0 {
                let loudness = -0.691 + 10.0 * log10(rms * rms + 1e-10)
                blockLoudness.append(loudness)
            }
        }
        
        // 计算积分响度（简化版本）
        guard !blockLoudness.isEmpty else { return -70.0 }
        
        // 排序并移除最低的10%
        let sortedLoudness = blockLoudness.sorted()
        let trimCount = max(1, sortedLoudness.count / 10)
        let trimmedLoudness = Array(sortedLoudness.dropFirst(trimCount))
        
        // 计算平均值
        let averageLoudness = trimmedLoudness.reduce(0, +) / Float(trimmedLoudness.count)
        
        return averageLoudness
    }
    
    private func applyHighPassFilter(samples: [Float], sampleRate: Float) -> [Float] {
        // 简化的高通滤波器（38Hz截止频率）
        let cutoffFreq: Float = 38.0
        let rc = 1.0 / (2.0 * Float.pi * cutoffFreq)
        let dt = 1.0 / sampleRate
        let alpha = rc / (rc + dt)
        
        var filteredSamples = samples
        var previousInput: Float = 0
        var previousOutput: Float = 0
        
        for i in 0..<filteredSamples.count {
            let currentInput = samples[i]
            let currentOutput = alpha * (previousOutput + currentInput - previousInput)
            filteredSamples[i] = currentOutput
            
            previousInput = currentInput
            previousOutput = currentOutput
        }
        
        return filteredSamples
    }
    
    private func applyAudioGainWithAVFoundation(inputURL: URL, outputURL: URL, gainDB: Float, completion: @escaping (Result<URL, Error>) -> Void) {
        let asset = AVAsset(url: inputURL)
        
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            completion(.failure(AudioProcessingError.exportSessionCreationFailed))
            return
        }
        
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        
        // 创建音频混合
        let audioMix = AVMutableAudioMix()
        let audioTracks = asset.tracks(withMediaType: .audio)
        
        guard !audioTracks.isEmpty else {
            completion(.failure(AudioProcessingError.noAudioTrack))
            return
        }
        
        let volumeScale = pow(10.0, gainDB / 20.0) // 转换dB到线性增益
        
        var audioMixInputParameters: [AVMutableAudioMixInputParameters] = []
        
        for audioTrack in audioTracks {
            let audioMixInputParameter = AVMutableAudioMixInputParameters(track: audioTrack)
            audioMixInputParameter.setVolume(volumeScale, at: .zero)
            audioMixInputParameters.append(audioMixInputParameter)
        }
        
        audioMix.inputParameters = audioMixInputParameters
        exportSession.audioMix = audioMix
        
        // 开始导出
        exportSession.exportAsynchronously {
            switch exportSession.status {
            case .completed:
                completion(.success(outputURL))
            case .failed:
                completion(.failure(exportSession.error ?? AudioProcessingError.exportFailed))
            case .cancelled:
                completion(.failure(AudioProcessingError.exportCancelled))
            default:
                completion(.failure(AudioProcessingError.unknownError))
            }
        }
    }
    

    
    private func createOutputURL() -> URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let outputURL = documentsPath.appendingPathComponent("processed_video_\(Date().timeIntervalSince1970).mp4")
        
        // 删除已存在的文件
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }
        
        return outputURL
    }
}

enum AudioProcessingError: Error, LocalizedError {
    case exportSessionCreationFailed
    case noAudioTrack
    case exportFailed
    case exportCancelled
    case unknownError
    case invalidArguments
    case unsupportedOperation
    
    var errorDescription: String? {
        switch self {
        case .exportSessionCreationFailed:
            return "无法创建导出会话"
        case .noAudioTrack:
            return "视频中没有音频轨道"
        case .exportFailed:
            return "视频导出失败"
        case .exportCancelled:
            return "导出被取消"
        case .unknownError:
            return "未知错误"
        case .invalidArguments:
            return "无效的参数"
        case .unsupportedOperation:
            return "不支持的操作"
        }
    }
}