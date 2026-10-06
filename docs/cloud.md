# Easy MAM Cloud

The app can keep media in an Easy MAM Cloud project. The same public API serves the web app (`easy-mam-web-interface`).

## What the person sees

- **Cloud tab:**
  - Signed out: sign in or create an account.
  - Signed in: the project's folders (bins) and files, a page at a time, with new folders and uploads (into the open folder, or a chosen one).
- **Folder sidebar:** on wide windows (desktops, tablets on their side) the folders are a tree in a sidebar, and are not repeated beside the files. Folders open with their arrow, and their subfolders are read then. Right-clicking one offers Upload files here, New folder and Share. Narrow screens show the folders with the files and a path above them.
- **Views:** large icons (the default), small icons or a list, as in the Files app. The library has the same choice; each remembers its own.
- **Search** (the field in the header), as the web app runs it:
  - **Words:** names, descriptions, tags and metadata (`Asset/search`).
  - **Pictures:** what the frames show (`Asset/vectorSearch`, a job followed until it is done). Results show the matching moments.
  - **Filters:** name, kind, date added, length, tag, description, minimum frame size, and whether a proxy or thumbnail exists (`Asset/getAssetList3`). A badge on the button counts the filters in use.
- **Right-click on a cloud file:** Open, Share…, Download (original or preview), Download to library (added and linked to its cloud copy), Open on this device, Copy name, Delete from Cloud (to the project's recycle bin).
- **Preview** (`/cloud/asset/:id`):
  - Images are zoomable. Videos stream from their HLS renditions with the account's token; nothing is downloaded.
  - Beside the preview (below it on phones), tabs:
    - **Info**.
    - **Tags:** add and remove.
    - **Metadata:** each metadata page as a form, with a field per type (text, number, date, time, list, checkbox …).
    - **Markers & trims:** as the web app's mobile layout. A bar under the player adds a marker at the playhead, or Mark In / Mark Out for a trim. The strip shows them on the timeline. The list can be searched and filtered, and each entry can be gone to, edited (name, In/Out timecode, frame steps, note), copied as timecode, turned into a new asset, or deleted.
  - App bar: Share, Download (original, preview, to library), Open on this device.
- **Sharing:** Share on a file or folder makes a public link, as on the web: allow downloads or not, expiry (24 hours to 30 days), and under Advanced a label and play/download limits. The link can be copied or opened. **Manage links** (Cloud header) lists active, revoked and expired links; a link can be copied, given a new address, or revoked.
- **Uploads** (`/cloud/uploads`):
  - Each file shows how much is sent, its speed and the time left.
  - After sending, the server's checks are shown in plain words: checking the file type, scanning for malware, finishing.
  - Pause, resume, cancel, retry (one file or all failed), clear finished.
  - Downloads are listed in their own section.
- **Library:**
  - **Card menus** (right-click, or touch and hold) offer **Upload to Cloud** (into the default upload folder) and **Upload to Cloud…** (choose the folder). Once a file is uploaded the menu offers **Show in Cloud** instead.
  - **Folder menus** offer **Upload folder to Cloud…**.
  - **Badge:** a cloud mark on the card shows the file is in the cloud. While it uploads the badge shows its progress; a failed upload shows a crossed-out cloud.
  - **Header:** a chip shows overall progress and opens the Uploads page.
- **Automatic upload of watched folders** (off by default): Settings → Library, or Settings → Cloud → Uploads, turns it on per folder. A few seconds after the library changes (and at launch, and after signing in), files of those folders without a cloud copy are queued. Each goes to *default upload folder / watched folder's name / its subfolders*; the folders are made when missing. Files already queued, or that failed this session, are not queued again.
- **Settings → Cloud:**
  - **Account:** name, email, project and role; the EMS Store plan with its trial and renewal dates and *Manage plan*; storage use; the server; sign-out.
  - **Uploads:** the default upload folder ("Uploads from Easy MAM AI" unless changed). It can be an existing cloud folder or a new name, made at the top of the project with the first upload. Then the automatic upload switch of each watched folder.
  - **Plan & license:** the license status and end date. Owners also get *Check for renewed license* and *Synchronize*.
  - **Members** (owners and admins, as on the web): members and open invitations. Invite by email as User or Admin, with an expiry; when no mail goes out, the invitation link is copied. Make someone Admin or User, remove them, copy or cancel an invitation. The owner can't be changed.
- **Activity → Overview:** the library in numbers and charts:
  - Files, videos and images; how many are described by the AI, and how many hours of video.
  - Rings for described, searchable, thumbnails and proxies.
  - The last 14 days: files added and analysed per day, with the time the work took.
  - Kinds and storage; the queue.
  - Files in the cloud and uploads in progress.

## The Easy MAM folder (Finder, Files, File Explorer, Linux file managers)

Like Dropbox or iCloud Drive, the project appears as **Easy MAM**:
- under Locations in Finder (macOS) and the Files app (iOS);
- in File Explorer's navigation pane (Windows);
- as `~/Easy MAM` with a sidebar bookmark (Linux).

On macOS and iOS it is the system's File Provider (`NSFileProviderReplicatedExtension`), a real place on disk (`~/Library/CloudStorage/…` on a Mac) that every app can open and save to.

**Turning it on:**
- A Mac keeps a new File Provider off until the person turns it on in System Settings → General → Login Items & Extensions → File Providers.
- Until then the system reports "Sync is not enabled". The app notices, and shows *Turn on…* in Settings → Cloud and on the Cloud tab.
- **Name:** Finder names it after the app's localized display name, "Easy MAM" (`macos/Runner/en.lproj/InfoPlist.strings`, `LSHasLocalizedDisplayName`). The non-localized `CFBundleDisplayName` must stay equal to the file name `Easy MAM AI.app`, or macOS ignores the localized one.

- **On demand:** folders and files show at once, with their size and thumbnail; a file downloads when it is opened (or with *Download Now*). The system frees space by removing downloads not used lately; they stay listed.
- **Two-way:**
  - Files added there upload (in parts, then the server's checks).
  - New folders, renames and moves go to the cloud.
  - Delete moves files to the project's recycle bin; a deleted folder is deleted in the cloud.
  - A file changed in place is uploaded as a new asset, and the old one goes to the recycle bin; it keeps its place and identity in Finder.
  - Hidden files (`.DS_Store`, `~$…`), links and packages stay on this device.
- **Cloud changes:** the extension lists again the folders looked into lately (up to 150), when the app signals it. That happens every 3 minutes while the app runs, when the app comes back to the foreground, and soon after the app's own uploads, new folders and deletes. With the app closed, the folder shows what it last saw, and opening and saving still work.
- **When it shows:** while signed in, for the project signed in to. It can be turned off in Settings → Cloud (*Show in Finder* / *Show in the Files app*), which also has *Open*; the Cloud tab has a *Show in Finder* button. Signing out removes it; the system keeps downloaded files and unsent changes in a recovery folder.

**How it works:**
- `native/CloudFileProvider/` is one Swift extension for both platforms:
  - `FileProviderExtension.swift`: listing, changes, downloads, uploads, rename, move, delete and thumbnails.
  - `CloudAPI.swift`: the same endpoints as the app.
  - `CloudItem.swift`: identifiers `bin-<id>` and `asset-<id>`.
  - `ItemIndex.swift`: what each folder held at the last look.
  - `SharedSession.swift`: the shared session.
- **Shared session:** `Runner/CloudFolder.swift` registers the domain (`easymam-p<project>`) and gives the app the app group's `Session` folder. There the app (`lib/data/cloud/shared_session.dart`) and the extension keep one `cloud.session`. Refresh tokens work once, so either side renews only while holding `cloud.session.lock` (created exclusively; one older than 30 s is stale). It reads the file again first, in case the other side already renewed, and writes the new tokens before letting go. A session saved the older way moves there by itself on first launch.
- `lib/features/cloud/cloud_drive.dart` keeps the domain in step with the account and the setting, and sends the signals.
- **Signing:** the extension loads only in a team-signed app. Both projects use automatic signing with team `W8628V4446`. The app groups are `W8628V4446.dev.easymam.easyMam` (macOS, no provisioning profile needed) and `group.dev.easymam.easyMam` (iOS). `scripts/add_file_provider.sh macos|ios` (re)creates the targets, embeds the extension and sets the signing. With a free (personal) team, iOS profiles last 7 days, so the iPhone build has to be installed again each week; Macs need no profile. Builds for other people's Macs need a paid team's Developer ID signature and notarization.
**Windows and Linux** use the same engine in Dart, with a thin native layer (channel `easymam/syncroot`). The folder is served by the app while it runs, as OneDrive's and Dropbox's apps do.
- **Engine:** `lib/data/cloud/cloud_sync_engine.dart` handles paths ↔ cloud folders and files:
  - listing (all pages; same names told apart as `name (2).ext`; names made safe for Windows);
  - downloads into a cache, with a version note;
  - uploads in parts with the server's checks;
  - rename/move, delete, a new version, and the changes since a folder was last listed.
- **Host:** `lib/features/cloud/cloud_sync_host.dart` answers the native side and passes cloud changes on every 3 minutes, and soon after the app's own changes. `CloudDrive` starts it when signed in (and turned on), and on sign-out removes the folder from the sidebar and the disk.
- **Windows** (`windows/runner/cloud_sync_root.cpp`, Cloud Files API, `cldapi.lib`, Windows 10 1709+):
  - A sync root at `%USERPROFILE%\Easy MAM` (identity `easymam-project:<id>`; another project's is cleared first).
  - Placeholders are made when a folder is first opened (`FETCH_PLACEHOLDERS`), and filled when a file is opened (`FETCH_DATA`, with progress so long downloads don't time out).
  - Deletes and renames are confirmed by the cloud first (`NOTIFY_DELETE` / `NOTIFY_RENAME`; refused ones stay); a move out of the folder deletes in the cloud.
  - A watcher uploads new files and folders and changed files (not in sync), then converts them to placeholders.
  - Cloud changes become new placeholders, removed ones, and emptied files with new content.
  - The navigation pane entry is registered under HKCU like OneDrive's, and removed on sign-out.
- **Linux** (`linux/runner/cloud_fuse.cc`, FUSE 3, built when `libfuse3-dev` is present):
  - A drive mounted at `~/Easy MAM`. Listings come from the cloud (kept 10 s); a file is downloaded when opened.
  - Files written there are sent when closed (new, or a new version), and mkdir/rename/delete go to the cloud.
  - Editors' own files (`.goutputstream-…`, `~` backups, swap files) stay local until renamed onto a real name, which is how GNOME apps save.
  - A GTK bookmark puts it in the Files sidebar.
- **Not tested on the systems themselves yet:** the native Windows and Linux code was written on a Mac and has not been compiled or run there. The engine and host are tested (`test/data/cloud_sync_engine_test.dart`, `test/features/cloud_drive_test.dart`).

## Signing in

Sign-in follows the Identity API's browser flow, as in the web app (`src/cloud/identity.ts`):

1. **Capabilities.** `GET /api/Login/Capabilities` gives the `Login`, `Register`, `ForceLogin` and `ExchangeCode` endpoints.
2. **Sign-in page.** The endpoint opens with `returnUrl=/` and a `callbackUrl` in the system's secure sign-in sheet, `ASWebAuthenticationSession` on macOS and iOS. The password is typed on the identity provider's page and the app never sees it.
3. **Exchange.** The page returns a one-time `code`, which `POST /api/Login/ExchangeCode` exchanges once.
4. **Result.** The result is handled by its `status`:
   - `login_ready`: signed in.
   - `requires_project_selection`: the person picks a project, then `Login/SelectProject`.
   - `requires_registration` or `incomplete_registration`: "Create my workspace" calls `Login/RegisterComplete` with managed storage. An invitation is accepted the same way.
   - `force_login_required`: "Continue here" signs in again through `ForceLogin`.
   - Anything else is explained to the person.

**Return address.** The app's own is `easymam://auth/callback`; the sheet hands it to the app (no URL scheme registration is needed). Until a server allows it, the app falls back to a local address, `http://localhost:<port>/auth/callback`. It tries ports 5173, 4173, 8080 and 3000, skipping any that is busy. The app answers that address itself for the moment of the sign-in, then closes the sheet (RFC 8252).

To have servers use the app's own address, allow it in the Identity API configuration:

- `Identity__AllowedFrontendOrigins`: add `easymam://auth`. The server reports `invalid_frontend_callback` until it is allowed.
- The callback path is `/auth/callback`, the default `Identity__FrontendCallbackPath`.
- Logto's post-sign-out redirect URIs: add `easymam://auth/signed-out` to end the provider session from the app as well.

**Session.**
- **Storage:** on macOS and iOS the project session lives in the app group's `Session/cloud.session`, shared with the Finder / Files extension (see above). The Keychain is not used on a Mac: local builds get a new signature with every build, and macOS would ask for the login password at each launch. Elsewhere it is a file only the user can read. It holds:
  - the access and refresh tokens and their expiry,
  - the EMS Store credential,
  - the refresh cookie the server sets on `/api/Login`.
- **Refresh:** it is renewed with `POST /api/Login/RefreshLogin?id_project=` shortly before the access token expires, and once more after a 401. Only one refresh runs at a time.
- **Ending:** only a definite refusal (400, 401, 403) ends the session. A network failure keeps it for the next try.
- **Sign-out:** `POST /api/Login/Logout` ends the session on the server and here; other devices stay signed in.

The default server is set in `AppSettings.defaultCloudServer`. It is the test server for now; replace it with the production address. People can change it on the sign-in screen or in Settings.

## Endpoints used

| Purpose | Endpoint |
| --- | --- |
| Capabilities, sign-in | `GET Login/Capabilities`, `Login/Login` · `Register` · `ForceLogin` (browser), `POST Login/ExchangeCode`, `Login/SelectProject`, `Login/RegisterComplete`, `Login/RefreshLogin`, `Login/Logout` |
| Folders | `GET Bin/getSubBinList?id_parent_bin=`, `POST Bin/createBin`, `POST Bin/createBinIfNotExist` |
| Files | `POST Asset/getAssetList?id_parent_bin=&limit=60&index=` (pages), `POST Asset/getAsset`, `POST Asset/Download`, `POST Asset/deleteAsset` |
| Uploads | `POST FileUpload/direct-upload`, then per part `GET …/parts/{n}` + PUT to storage (Presigned) or `PUT …/parts/{n}/content` (MeteredProxy), `POST …/complete`, `DELETE …` (abort), `GET FileUpload/GetUploadSecurityStatus` |
| Account | `GET Login/ProjectQuota`; EMS Store `GET /api/licenses/me` with the Store credential |
| Search | `POST Asset/search` (words), `POST Asset/vectorSearch` + `GET Asset/vectorSearchJobs/{id}` (pictures), `POST Asset/getAssetList3` (filters) |
| Tags, metadata | `AssetMetadata/getAssetTagList` · `addAssetTag` · `deleteAssetTag`; `getMetadataPageList`, `updateAssetMetadata`, `Metadata/getMetadataItemList` |
| Markers & trims | `Asset/getAssetTrimPoints` · `addNewTrimPoint` · `editTrimPoint` · `deleteTrimPoint` · `createAssetFromTrimpoint` (type 0 trim, 1 marker; milliseconds) |
| Sharing | `GET Shared/list`, `POST Shared/create`, `update/{id}`, `revoke/{id}`, `rotate/{id}` |
| Members | `AdminPanel/getCloudProjectMembers` · `getUserInvitations` · `inviteUser` · `cancelUserInvitation` · `updateCloudProjectMemberRole` · `removeCloudProjectMember` |
| License | `GET Login/ProjectLicense`, `POST Login/RenewLicense`, `POST Login/SyncLicense?discoverCurrentLicense=true` |

Every authenticated call carries `Authorization: Bearer` and `id_project`.

**When the server fails:**
- **Retries:** reads (GET, and POSTs that only read, such as `Asset/getAssetList`, `Asset/search` or `Bin/createBinIfNotExist`) are tried up to three more times on 502, 503, 504 or a network failure, after 0.4 s, 1.2 s and 3 s, or the server's `Retry-After` when it is 10 s or less. A call that never reached the server is tried again whatever it is. A change that may have reached it is never repeated.
- **Open folder:** a folder that still can't be read is read again by itself, after 5 s, 15 s, 30 s and then every minute while it is on screen. The message names the call that failed, e.g. `GET Bin/getSubBinList · HTTP 503`.
- **Check connection** (on that message, and in Settings → Cloud next to the server) runs each service once: server, account, folders, files, sharing and members. It shows each answer and its time, and the report can be copied.

**How uploads behave:**
- **Parallel:** two files go at a time.
- **Retries:** a part that fails on the network, or with 408, 429 or 5xx, is sent again up to four times. The waits grow, or follow the server's Retry-After.
- **Failure:** after that the file fails. Retry continues from that part while the upload session is valid.
- **Refusals:** a quota or validation refusal releases the session, so a retry starts again from the beginning.
- **Duplicates:** files are always added as new assets (`existingFileAction: 0`).
- **Linking:** a finished upload is linked to its library item in `library.db` (`cloud_links`).

## Code

- **`app/lib/data/cloud/`:** the HTTP client (`cloud_client.dart`), the endpoints (`cloud_api.dart`, and `cloud_api_features.dart` for search, tags, metadata, markers, sharing, members and the license) and the response types (`cloud_models.dart`).
- **`app/lib/features/cloud/`:**
  - `cloud_sign_in.dart`: the sheet and the return address.
  - `cloud_account.dart`: the session and its steps.
  - `cloud_folder.dart`: browsing.
  - `cloud_uploads.dart` and `cloud_downloads.dart`: transfers; `cloud_auto_upload.dart`: watched folders that follow into the cloud.
  - `cloud_search.dart`, `cloud_asset_details.dart` (tags, metadata, markers and trims).
  - The pages, and `widgets/`.
- **Native:** `CloudAuth.swift`, one copy in each runner: `authenticate`, `cancelAuthentication`, and `secureRead` / `secureWrite` / `secureDelete` on the `easymam/platform` channel.
- **Tests:**
  - `test/features/cloud_test.dart` and `test/widget/cloud_flow_test.dart` run against `test/helpers/fake_cloud.dart`, a local server that answers like Easy MAM. It covers sign-in, rotation, browsing, multipart uploads and the checks, automatic upload into nested folders, and the members settings.
  - They do not use a real account.
