# Changelog

## 1.0.3

### Added
- Odoo 20 support. The app works with Odoo 16 to 20.
- An app lock: the fingerprint, face or phone PIN is asked for on opening the
  app and on returning to it.
- Sign-in on Odoo servers that hide their database list.
- A warning on the sign-in screens when a server uses `http://`.
- A dialog that says when a new version of the app is available.
- Landscape layouts for the main pages and the vehicle details.
- An access denied message for users without rights to the Fleet app.

### Changed
- Android and iOS are built from the same code.
- Session ids moved to secure storage. Nobody has to sign in again.
- Amounts are shown in the currency of the record or the active company.
- The dashboard's costs include contracts.
- Pickers search on the server and load more rows while scrolling.
- The name on the sign-in screen is set in Manrope, an open source font.
- Unused code, packages, images and log output were removed, and classes are
  described with doc comments.

### Fixed
- Editing a vehicle only sends what was changed, and always to that vehicle.
- Numbers keep their value when a vehicle is edited.
- Amounts can be typed with a comma or a dot.
- Editing a contract keeps its included services.
- Files and photos attached on Odoo 16 to 19 can be opened again. Files uploaded
  with an older version have to be uploaded once more.
- The profile and unsent changes of one account never reach another one.
- A change that Odoo refuses is no longer shown as saved; Odoo's reason is shown
  instead.
- A list that can't be loaded says so and can be retried, instead of looking
  empty.
- The password reset only reports success when Odoo confirms the email.
- A server or database that is only down for a while no longer signs the user
  out.
- An expired database is reported at sign-in and when returning to the app.
- Saving a vehicle with empty linked fields no longer fails.
- The app also starts on phones that can't play the opening video.
