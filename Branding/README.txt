EleRun app icon: Sprint (final)

In this repo: the app icon itself lives in EleRun/Assets.xcassets/AppIcon.appiconset. This folder
keeps the vector sources (SVG): the icon master, the mark, the name, the logo lockups and the
Icon Composer layers. The PNG exports ship in EleRun-Sprint-Icon.zip.

The mark: an E and an R built into one letter. The E's arms are the speed trail, the R leans
14 degrees like a sprinter, its leg bends at the knee, and the teal dot is the runner's head
(the same dot that marks you on the cardio age dial).

AppIcon.appiconset/   Drop-in replacement for EleRun/Assets.xcassets/AppIcon.appiconset
  AppIcon.png          Default, 1024 x 1024, opaque (no alpha). Also used for the App Store.
  AppIcon-Dark.png     iOS 18+ Dark appearance (transparent background; iOS draws the dark backing)
  AppIcon-Tinted.png   iOS 18+ Tinted appearance (grayscale on transparent; iOS applies the tint)
  Contents.json        Xcode format listing the three appearances

Icon-Composer-layers/  Optional, for the iOS 26 and later glass look: build an .icon file in
  Icon Composer (comes with Xcode 26) from these, back to front: 1-background, 2-letter, 3-dot.
  They are flat on purpose. Icon Composer adds the glass, highlights and depth.

Brand/
  EleRun-mark(.svg/.png)                      The mark alone, full color, transparent background
  EleRun-mark-white                           One-color white, for photos and colored backgrounds
  EleRun-lockup-horizontal                    Mark + name, white name (for dark backgrounds)
  EleRun-lockup-horizontal-for-light-backgrounds   Same, near-black name
  EleRun-lockup-stacked                       Mark above the name
  EleRun-wordmark-white / -black              The name alone
  EleRun-icon-rounded-1024.png                The icon with rounded corners, for your website and socials

EleRun-icon-master.svg  Full-resolution vector master of the default icon.

Colors: ember #FF6B2C (gradient #FFA25E to #E4410C), teal #2BD9C6, ink #F5F5F7 on black.
The name is set in Inter Display ExtraBold Italic (SIL Open Font License) and converted to outlines,
so no font is needed to use these files.
