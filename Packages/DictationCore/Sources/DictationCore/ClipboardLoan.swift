/// Borrowing the clipboard to paste, then giving back what was on it.
///
/// Several pastes can share one loan: the original is saved before the first and given back
/// after the last. Anything copied by someone else in between counts as the new original.
public struct ClipboardLoan<Contents> {
    private var active: (original: Contents, ourChangeCount: Int)?

    public init() {}

    /// Call just before writing to the clipboard.
    public mutating func borrow(changeCount: Int, contents: @autoclosure () -> Contents) {
        if let active, active.ourChangeCount == changeCount { return }
        active = (contents(), changeCount)
    }

    /// Call right after writing, so later changes by others can be told apart from ours.
    public mutating func wrote(changeCount: Int) {
        active?.ourChangeCount = changeCount
    }

    /// Ends the loan. Returns what to put back, or nil if someone copied something newer.
    public mutating func giveBack(changeCount: Int) -> Contents? {
        defer { active = nil }
        guard let active, active.ourChangeCount == changeCount else { return nil }
        return active.original
    }
}
