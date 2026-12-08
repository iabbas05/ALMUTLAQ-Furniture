# CityW 0.15

Indoor map: after scanning a rectangular room, Camera Room records ordered floor waypoints and saves them in room coordinates with the design. The planner and PICO viewer display saved routes. GLB export from the WebXR viewer includes floor, walls, furniture and route markers. Older room files and links keep working.

Research references: PathMarkAR for placed and saved waypoints; morhenny/ar-navigation for a portable route data model; Mapbox React Native AR for the separation of tracking from map coordinates; cartesiancs/map3d for 3D map export. CityW uses local ARKit tracking and room-relative layouts. The Android ARCore/Cloud Anchors and Mapbox stacks are not runtime dependencies, and outdoor geospatial navigation and cloud re-localization are not enabled.

Local verification: web route link backward compatibility and bounds, JavaScript checks and Swift syntax. Mac CI uses the alternate Intel runner label after the previous runs queued. LiDAR, AR and PICO require hardware verification. The viewer requires an HTTPS host.

# CityW 0.14

Camera Room adds an ARKit two-point measuring mode inspired by protocorn/AR-Furniture-App. Detect horizontal and vertical surfaces, place two markers and display the straight-line 3D distance in centimeters. Measurements are estimates. Switching back to placement preserves furniture. Swift checks exercise first point, near-duplicate rejection, 3D distance and restart on the third point. Device acceptance remains pending.

# CityW 0.13

Camera Room now saves the arrangement from a successful rectangular LiDAR scan into the existing planner. Coordinates and heading are relative to the scanned walls. Items extending outside the room must be moved before saving. PICO sharing uses the existing room export. Tests cover transformed center, heading and item bounds. Device acceptance remains pending.

# CityW 0.12

The native product page now shows dimensions, interactive 360-degree inspection and phone-camera AR together. The same measured CityW geometry is used in the preview, planner and AR. ARKit coaching guides surface discovery. Delete and reset controls distinguish selection from the full layout.

References reviewed for interaction patterns only:
- ali-moradi-design/3d-furniture-ar: filtered product listings, product details with dimensions, 3D inspection and the room action.
- ianfromdover/furniture-ar: surface placement and move, rotate and remove gestures.
- Akanksha0401/AR-Furniture-E-commerce-website: furniture product to iPhone AR journey.

Device acceptance: camera permission, unsupported hardware, floor discovery, movement, rotation and reset. PICO room links need a configured HTTPS viewer. Merchant account and payment integration are pending. There are no new Blender assets or external code copies.

