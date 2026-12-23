import CoreGraphics

/// The app's spacing scale (a 4 pt grid): every padding, stack spacing and margin uses one of these, never a number
/// of its own, so screens line up and breathe the same way.
///
/// - `l` (16) is the screen gutter and the padding of a card, like the system's lists.
/// - `xl` (24) separates blocks of a screen; `s` / `m` separate items inside a block.
///
/// `nonisolated` (here and below): plain constants, usable in layout closures that run off the main actor
/// (`alignmentGuide`...), not only in views.
nonisolated enum Space {
    /// 2: lines of one item (name and text of a row), bubbles of one run.
    static let xxs: CGFloat = 2
    /// 4: an icon and its text, tags in a row.
    static let xs: CGFloat = 4
    /// 8: items of a group (buttons of a bar, lines of a card).
    static let s: CGFloat = 8
    /// 12: a picture and the text beside it, controls of a form.
    static let m: CGFloat = 12
    /// 16: the screen gutter, the inside of cards and floating bars.
    static let l: CGFloat = 16
    /// 20: the inside of a list's rounded card, on every side: the room the system's rows leave from its edge, so a
    /// drawn block (a chart, the balance) lines up with the rows and headers around it.
    static let row: CGFloat = 20
    /// 24: between blocks of a screen.
    static let xl: CGFloat = 24
    /// 32: around a screen's hero (sign-in header).
    static let xxl: CGFloat = 32
}

/// Heights of controls (Apple's minimum touch target is 44 pt).
nonisolated enum Size {
    /// Buttons, the composer, floating bars.
    static let control: CGFloat = 44
    /// Text fields of forms and the link field.
    static let field: CGFloat = 48
    /// The send button inside the composer: concentric with it (44 - 2 x 6).
    static let inner: CGFloat = 32
    /// The picture of a conversation in the list, as in Messages (rows of about 80 pt).
    static let rowAvatar: CGFloat = 44
    /// The picture beside group messages.
    static let groupAvatar: CGFloat = 28
    /// The icon tile of a settings row (the system's own size), and the larger one of a tool; also the mark or picture
    /// at the start of a two-line row, so the texts of every such list start on the same line.
    static let tile: CGFloat = 29
    static let toolTile: CGFloat = 36
    /// The picture at the top of an account's or a channel's page.
    static let profile: CGFloat = 56
    /// The logo over the sign-in form.
    static let logo: CGFloat = 84
    /// The color dot of a tag.
    static let dot: CGFloat = 12
    /// A color to pick (tags, categories) and a category's round mark in a list.
    static let swatch: CGFloat = 36
    /// A chart in a card (spending per day, each category's share).
    static let chart: CGFloat = 220
    /// An app's icon (Ứng dụng IPA): beside a switch in a settings list, in the install preview, on its own page.
    static let appIconSmall: CGFloat = 32
    static let appIcon: CGFloat = 60
    static let appIconLarge: CGFloat = 72
    /// The app in the middle of the install sheet (installing, installed).
    static let appIconHero: CGFloat = 96
    /// A bank transfer's QR code on its page.
    static let qr: CGFloat = 240
    /// A short progress bar at the end of a row (signing an app).
    static let rowProgress: CGFloat = 76
}

/// The widest a block gets on an iPad or in landscape, centered on the screen.
nonisolated enum Width {
    /// A message in the middle of the screen.
    static let message: CGFloat = 420
    /// The sign-in form.
    static let form: CGFloat = 480
    /// A tool with a single column (a link to paste, its result).
    static let tool: CGFloat = 560
    /// Reading and practice (a Rubik lesson, the timer).
    static let page: CGFloat = 720
}

/// Corner radii. Nested shapes are concentric: inner radius = outer radius - the padding between them.
nonisolated enum Radius {
    /// Panels and cards (grouped content, the sign-in form, the TikTok card).
    static let card: CGFloat = 28
    /// A 44 pt control is a capsule.
    static let control: CGFloat = Size.control / 2
    /// Message bubbles and the pictures in them; `joined` is the corner between two bubbles of a run.
    static let bubble: CGFloat = 20
    static let joined: CGFloat = 6

    /// A shape inside another, *padding* in from its edge.
    static func inner(_ outer: CGFloat, padding: CGFloat) -> CGFloat { max(outer - padding, Space.xs) }

    /// An icon tile (Settings-style): the system's app icon proportion.
    static func tile(_ size: CGFloat) -> CGFloat { (size * 0.225).rounded() }
}
