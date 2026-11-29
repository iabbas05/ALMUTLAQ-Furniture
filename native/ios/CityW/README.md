# CityW for iPhone

Open CityW.xcodeproj on a Mac with Xcode and an iOS simulator installed. Select
the CityW scheme and a simulator, then Run. The app targets iOS 17 or later.
Run `bash build-ios.sh simulator` to execute the saved-room checks and build
for the simulator. Run `bash build-ios.sh unsigned` to run the same checks
and package a device build for signing as `build/CityW_Preview_Unsigned.ipa`.
An unsigned IPA cannot be installed directly.

The demo includes the Arabic storefront, search and categories, product
detail, favorites, a local bag, and a room editor with 2D/3D views. Room edits
save locally under a stable room ID. A saved design includes room measurements,
product IDs, positions, and rotations. Reopening the same room updates it in place.

Camera preview and LiDAR require a physical compatible iPhone. In Xcode, select
your development team for a device build. Add your authorized bundle identifier
before any distributed build. The camera path places demo geometry by tapping a
detected horizontal plane. RoomPlan estimates a rectangular footprint and lets
the user review the measurements before saving. It requires four walls
matching a closed rectangle. Incomplete or irregular outlines return to
manual entry for a rectangular area of the room.

## Demo data and integration

- The CityW sofa photo and SKU 23_88_1 are from CityW’s product page. Sample
  dimensions and procedural furniture are illustrative and visibly marked.
- The planner hero image is a Blender render of an illustrative CityW room.
- `cityw-demo://product/23_88_1` opens the product in the app for testing.
  Website routing requires an approved domain and Apple Associated Domains.
- Favorites, rooms, and bag are local. Live checkout, customer accounts,
  cross-device sync, and catalogue/inventory APIs need CityW access.
- Design follows the approved petrol-blue CityW mockups. Compare running app
  screenshots before signing off on a visual match.

## Verification status

Swift syntax, Xcode project references, camera permission and URL metadata,
and bundled JPEG files passed local static checks. Xcode compilation, signing,
simulator screenshots, and real-device AR/RoomPlan have yet to be verified.

Suggested device run: create a room, place and rotate a piece, save, force quit,
relaunch, and reopen the same room. Edit and save again, then confirm only one
entry exists. Test camera permission denied, AR placement/reposition, and a
LiDAR scan with manual correction before saving.
