# cd assets && vhs demo.tape  ->  assets/demo.gif
# Writes demo namespaces under acme/ in your real keychain; remove them afterwards:
#   ichain --unset acme/stripe STRIPE_KEY; ichain --unset acme/db DATABASE_URL
# No Hide blocks: with them vhs 0.12.1 drops its ttyd connection mid-recording.
Output demo.gif

Set Shell bash
Set FontSize 22
Set Width 1200
Set Height 640
Set Padding 32
Set Margin 24
Set MarginFill "#F0EEE9"
Set WindowBar Colorful
Set BorderRadius 14
Set Theme "Catppuccin Mocha"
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
