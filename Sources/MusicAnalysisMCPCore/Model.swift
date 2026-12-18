import Foundation

public enum AnalysisKind: String, Sendable, CaseIterable, Hashable {
    case rhythm
    case key
    case loudness
    case pace
    case structure
    case instrumentActivity
}

public struct TimeSpan: Sendable, Equatable {
    public let start: Double
    public let duration: Double

    public init(start: Double, duration: Double) {
        self.start = start
        self.duration = duration
    }
}

public struct TimedNumber: Sendable, Equatable {
    public let time: Double
    public let value: Double

    public init(time: Double, value: Double) {
        self.time = time
        self.value = value
    }
}

public struct RangedNumber: Sendable, Equatable {
    public let range: TimeSpan
    public let value: Double

    public init(range: TimeSpan, value: Double) {
        self.range = range
        self.value = value
    }
}

public struct KeyRange: Sendable, Equatable {
    public let range: TimeSpan
    public let tonic: String
    public let mode: String

    public init(range: TimeSpan, tonic: String, mode: String) {
        self.range = range
        self.tonic = tonic
        self.mode = mode
    }
}

public struct RhythmAnalysis: Sendable, Equatable {
    public let beats: [Double]
    public let bars: [Double]
    public let beatsPerMinute: Double?

    public init(beats: [Double], bars: [Double], beatsPerMinute: Double?) {
        self.beats = beats
        self.bars = bars
        self.beatsPerMinute = beatsPerMinute
    }
}

public struct LoudnessAnalysis: Sendable, Equatable {
    public let integrated: TimedNumber
    public let peak: TimedNumber
    public let momentary: [TimedNumber]
    public let shortTerm: [TimedNumber]

    public init(
        integrated: TimedNumber, peak: TimedNumber, momentary: [TimedNumber],
        shortTerm: [TimedNumber]
    ) {
        self.integrated = integrated
        self.peak = peak
        self.momentary = momentary
        self.shortTerm = shortTerm
    }
}

public struct StructureAnalysis: Sendable, Equatable {
    public let sections: [TimeSpan]
    public let segments: [TimeSpan]
    public let phrases: [TimeSpan]

    public init(sections: [TimeSpan], segments: [TimeSpan], phrases: [TimeSpan]) {
        self.sections = sections
        self.segments = segments
        self.phrases = phrases
    }
}

public struct InstrumentTrack: Sendable, Equatable {
    public let instrument: String
    public let ranges: [TimeSpan]?
    public let activity: [TimedNumber]

    public init(instrument: String, ranges: [TimeSpan]?, activity: [TimedNumber]) {
        self.instrument = instrument
        self.ranges = ranges
        self.activity = activity
    }
}

public struct Analysis: Sendable, Equatable {
    public var rhythm: RhythmAnalysis?
    public var key: [KeyRange]?
    public var loudness: LoudnessAnalysis?
    public var pace: [RangedNumber]?
    public var structure: StructureAnalysis?
    public var instrumentActivity: [InstrumentTrack]?

    public init(
        rhythm: RhythmAnalysis? = nil, key: [KeyRange]? = nil, loudness: LoudnessAnalysis? = nil,
        pace: [RangedNumber]? = nil, structure: StructureAnalysis? = nil,
        instrumentActivity: [InstrumentTrack]? = nil
    ) {
        self.rhythm = rhythm
        self.key = key
        self.loudness = loudness
        self.pace = pace
        self.structure = structure
        self.instrumentActivity = instrumentActivity
    }
}

public struct ExportReceipt: Sendable, Equatable {
    public let path: String
    public let bytes: Int

    public init(path: String, bytes: Int) {
        self.path = path
        self.bytes = bytes
    }
}
