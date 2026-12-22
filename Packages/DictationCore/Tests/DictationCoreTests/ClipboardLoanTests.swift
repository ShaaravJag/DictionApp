import Testing

@testable import DictationCore

@Suite struct ClipboardLoanTests {
    /// A pretend clipboard with macOS's change counter.
    struct Clipboard {
        var contents: String
        var changeCount = 10
        mutating func set(_ text: String) {
            contents = text
            changeCount += 1
        }
    }

    func paste(_ text: String, _ clipboard: inout Clipboard, _ loan: inout ClipboardLoan<String>) {
        loan.borrow(changeCount: clipboard.changeCount, contents: clipboard.contents)
        clipboard.set(text)
        loan.wrote(changeCount: clipboard.changeCount)
    }

    func giveBack(_ clipboard: inout Clipboard, _ loan: inout ClipboardLoan<String>) {
        if let original = loan.giveBack(changeCount: clipboard.changeCount) { clipboard.set(original) }
    }

    @Test func onePasteRestoresTheOriginal() {
        var clipboard = Clipboard(contents: "original"), loan = ClipboardLoan<String>()
        paste("one", &clipboard, &loan)
        giveBack(&clipboard, &loan)
        #expect(clipboard.contents == "original")
    }

    @Test func overlappingPastesRestoreTheOriginal() {
        var clipboard = Clipboard(contents: "original"), loan = ClipboardLoan<String>()
        paste("one", &clipboard, &loan)
        paste("two", &clipboard, &loan)
        giveBack(&clipboard, &loan)
        #expect(clipboard.contents == "original")
        #expect(loan.giveBack(changeCount: clipboard.changeCount) == nil)
    }

    @Test func copyAfterThePasteIsKept() {
        var clipboard = Clipboard(contents: "original"), loan = ClipboardLoan<String>()
        paste("one", &clipboard, &loan)
        clipboard.set("copied")
        giveBack(&clipboard, &loan)
        #expect(clipboard.contents == "copied")
    }

    @Test func copyBetweenTwoPastesIsKept() {
        var clipboard = Clipboard(contents: "original"), loan = ClipboardLoan<String>()
        paste("one", &clipboard, &loan)
        clipboard.set("copied")
        paste("two", &clipboard, &loan)
        giveBack(&clipboard, &loan)
        #expect(clipboard.contents == "copied")
    }

    @Test func aLaterPasteStartsFresh() {
        var clipboard = Clipboard(contents: "original"), loan = ClipboardLoan<String>()
        paste("one", &clipboard, &loan)
        giveBack(&clipboard, &loan)
        clipboard.set("newer")
        paste("two", &clipboard, &loan)
        giveBack(&clipboard, &loan)
        #expect(clipboard.contents == "newer")
    }
}
