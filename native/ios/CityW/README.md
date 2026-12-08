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
- Favorites and saved rooms stay on this device. The Shop tab loads live products with native search, pagination and prices. Registration, login, order history, cart and hosted checkout share the app’s persistent WebKit session. The cart, checkout, account and orders use the retailer session. An official sofa can be added by quantity from its detail page or a saved room. Demo furniture is planning-only. Old local selections appear under More for explicit transfer.
- Design follows the approved petrol-blue CityW mockups. Compare running app
  screenshots before signing off on a visual match.

## Verification status

GitHub Actions builds and checks the project on macOS. Purchase verification uses a disposable cart up to the checkout form. Payment, order confirmation and hardware AR/LiDAR require separate acceptance.
