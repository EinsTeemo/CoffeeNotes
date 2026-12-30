# Coffee Notes

An iPhone app for keeping notes about specialty coffee. Designed for iPhone Duo, folded and unfolded.
Needs iOS 27.1 or later and Xcode 27.1 or later.

- **List**: all coffees, newest first. Tap + to add one, swipe left to delete one.
- **Coffee page**: photo, name, roaster, farm/producer, origin, processing, altitude, tasting notes,
  bags and notes. Tap the pencil to edit.
- **Tasting notes**: one tag each. Return or a comma finishes a tag, and tags used before are suggested,
  so the same note is always spelled the same way.
- **Bags**: each has its own date and size. Add another one when a coffee is bought again.
- **Recipes**: any number per coffee, for V60, Hario Switch, Fellow Aiden or another method.
  Coffee, total water, grind size and the calculated brew ratio are at the top of each one.
  Tap a value to change it. The method itself is at the end of the page.
- **Unfolded**: the list stays beside the open coffee, and a recipe fills the whole screen with its key values large.
  Folding or unfolding keeps the page that is open and what was typed.
- **Photo**: text recognition (Vision) and Apple's on-device model fill in the details. Nothing leaves the phone.
  Details that aren't printed stay empty, and text you typed yourself is never overwritten.
  Without Apple Intelligence, only captioned details such as "Process: Washed" are found.

## Install

Connect the iPhone, open `CoffeeNotes.xcodeproj`, choose the iPhone at the top and press Run.
The first time, choose your team under CoffeeNotes > Signing & Capabilities, or put it in `Local.xcconfig`
as described in `Signing.xcconfig`.

## Test

Press Command-U with the folded iPhone Duo simulator selected. `testPhotoFillsForm` needs a bag photo as the
newest picture in the simulator's library (`CoffeeNotesTests/Bags/bag-en.png`).
`testUnfoldingKeepsPageAndText` and `testKeyboardUnfolded` only run with TEST_RUNNER_FOLDS=1. Fold, unfold and turn
the simulator in Device Hub when the log says `POSE closed`, `POSE open` or `POSE upright`.
To see what is read from your own photos:

    TEST_RUNNER_BAG_PHOTOS=/path/to/photos xcodebuild test -project CoffeeNotes.xcodeproj -scheme CoffeeNotes \
      -destination 'platform=iOS Simulator,name=iPhone Duo' -only-testing:CoffeeNotesTests/BagReaderTests/testOwnPhotos
