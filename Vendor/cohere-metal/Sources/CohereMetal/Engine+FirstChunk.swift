extension Engine {
    /// The length of the first chunk that `transcribe` would cut from a recording that is still growing.
    /// Nil while the recording is so short that more audio could still move the cut.
    public func firstChunk(of audio: [Float]) -> Int? {
        guard audio.count > Int((cfg.mel.max_clip_s * 16000).rounded()) else { return nil }
        return Engine.split(audio, config: cfg.mel).first?.count
    }
}
