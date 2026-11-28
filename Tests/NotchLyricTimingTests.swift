// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Lyrics timed only by when each line starts light word by word at the
/// song's own pace, finishing as the line is sung rather than at the next.
enum NotchLyricTimingTests {
    static func run(_ suite: TestSuite) {
        suite.expect(NotchLyricTiming.syllables(in: "I") == 1 && NotchLyricTiming.syllables(in: "time") == 1
                     && NotchLyricTiming.syllables(in: "baby") == 2 && NotchLyricTiming.syllables(in: "beautiful") == 3,
                     "syllables count vowel groups and leave a silent e out")
        suite.expect(NotchLyricTiming.syllables(in: "你好") == 2, "each Chinese character is a syllable")
        let text = "Baby, I like  your style"
        suite.expect(NotchLyricTiming.split(text).map(\.text).joined() == text,
                     "the words put back together are the line as written")

        // One Dance's opening: the line is sung in about two seconds, then a long pause.
        let line = NotchLyricLine(time: 3.44, text: "Baby, I like your style")
        let words = NotchLyricTiming.words(of: line, next: 11.44, pace: 4.5)
        suite.expect(words.count == 5 && abs((words.first?.start ?? 0) - 3.44) < 0.001,
                     "each word is timed, the first as the line starts")
        suite.expect(zip(words, words.dropFirst()).allSatisfy { abs($0.end - $1.start) < 0.0001 },
                     "each word starts as the one before ends")
        suite.expect((words.last?.end ?? 99) < 3.44 + 2.5,
                     "a line ends as it is sung, not crawling on through the pause before the next")
        let tight = NotchLyricTiming.words(of: line, next: 4.2, pace: 4.5)
        suite.expect((tight.last?.end ?? 99) <= 4.2, "a line sung straight into the next ends before it")
        suite.expect(NotchLyricTiming.words(of: NotchLyricLine(time: 1, text: ""), next: 5, pace: 4.5).isEmpty,
                     "an instrumental passage has no words to light")
        suite.expect(words[1].progress(at: words[1].start - 0.1) == 0 && words[1].progress(at: words[1].end) == 1,
                     "a word lights over its own time")

        // A brisk verse sung line into line reads as a fast pace; too few lines, the default.
        let verse = (0..<8).map { NotchLyricLine(time: Double($0) * 1.2, text: "running through the city lights at night") }
        let pace = NotchLyricTiming.pace(of: verse)
        suite.expect(pace > 6 && NotchLyricTiming.paceRange.contains(pace), "a song's pace comes from its lines sung back to back")
        suite.expect(NotchLyricTiming.pace(of: Array(verse.prefix(2))) == NotchLyricTiming.defaultPace,
                     "too few lines to tell keeps a typical pace")
    }
}
