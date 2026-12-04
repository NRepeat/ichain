# cd assets && vhs demo.tape  ->  assets/demo.gif
# Writes demo namespaces under acme/ in your real keychain; remove them afterwards:
#   ichain --unset acme/stripe STRIPE_KEY; ichain --unset acme/db DATABASE_URL
# No Hide blocks: with them vhs 0.12.1 drops its ttyd connection mid-recording.
Output demo.gif

Set Shell bash
Set FontSize 22
Set Width 1200
Set Height 540
Set Padding 32
Set Margin 24
# colors taken from assets/icon.png: aqua frame, pale mint glass, deep teal text
Set MarginFill "#92CECE"
Set WindowBar Colorful
Set BorderRadius 14
Set Theme { "name": "ichain", "background": "#EAF7F4", "foreground": "#1E3F3C", "cursor": "#4FB3A8", "selection": "#C4E8E0", "black": "#1E3F3C", "red": "#C0605A", "green": "#2E8B6E", "yellow": "#B08A3E", "blue": "#2E8B84", "purple": "#6C7FB0", "cyan": "#3FA3A0", "white": "#EAF7F4", "brightBlack": "#5F807C", "brightRed": "#D0706A", "brightGreen": "#3FA37E", "brightYellow": "#C09A4E", "brightBlue": "#3FA39C", "brightPurple": "#7C8FC0", "brightCyan": "#55B8B4", "brightWhite": "#FFFFFF" }
Set Framerate 30
Set TypingSpeed 65ms
Set CursorBlink false

Sleep 600ms
Type "ichain --set acme/stripe STRIPE_KEY"
Sleep 400ms
Enter
Sleep 700ms
Type@45ms "sk_test_51Hdemo9xQ2vLk8"
Sleep 300ms
Enter
Sleep 900ms

Type "ichain --set acme/db DATABASE_URL"
Sleep 400ms
Enter
Sleep 700ms
Type@45ms "postgres://app@db.local/acme"
Sleep 300ms
Enter
Sleep 1200ms

Type "ichain --list acme"
Sleep 400ms
Enter
Sleep 2200ms

Type "# an agent runs this; values reach the child, not the transcript"
Sleep 700ms
Enter
Type "ichain acme/stripe,acme/db ./deploy.sh"
Sleep 400ms
Enter
Sleep 3500ms
