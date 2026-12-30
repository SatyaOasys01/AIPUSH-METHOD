# BTMS Tenders for iPhone

Flutter app for the AI-BTMS Tender Intelligence server (version 1.6.0). It uses the server you already run. Nothing on the server needs to change.

Built for Flutter 3.50.4.

## 1. Get the app file (no Mac needed)

Apple allows iPhone apps to be built only on a Mac. GitHub lends you one.

1. Create a **private** repository on github.com, with the main branch named `main`.
2. Double-click `GITHUB-PUSH.bat` in this folder, paste the repository address and sign in. It installs Git if needed and sends everything. Run it again after any change.
3. Open the *Actions* tab. *iPhone app* starts by itself. If not, choose it and press *Run workflow*.
4. When the *iphone* job is green, open the run and download **BTMS-Tenders-iPhone** at the bottom. Unzip it to get `BTMS-Tenders-unsigned.ipa`.

If a job is red, open it and copy the red lines. They say what to fix.

On private repositories GitHub counts Mac minutes at a higher rate than normal minutes, so check your free allowance.

## 2. Put it on the iPhone from Windows

The file is unsigned. An Apple account has to sign it.

- **For your own test:** a sideloading tool for Windows, such as Sideloadly, signs it with a free Apple account over USB. Apple makes such an app stop after 7 days, and then you install it again. The tool is made by a third party and asks for an Apple account, so a separate one is a good idea. Switch on *Settings > Privacy & Security > Developer Mode* on the iPhone, and trust the account under *General > VPN & Device Management*.
- **For the team:** use the paid Apple Developer Program with TestFlight.

## 3. Sign in

1. Start AI-BTMS on the PC (`2-START.bat`) and allow the firewall when it asks.
2. Connect the iPhone to the same Wi-Fi.
3. Open the app and enter the server address, for example `192.168.1.20:8001`, then your normal email and password.
4. Press *Allow* when the iPhone asks about the local network. If you refused, switch it on under *Settings > Privacy & Security > Local Network*.

Check first in Safari: `http://192.168.1.20:8001` should show the AI-BTMS website. If it does not, the app can't connect either.

The connection is not encrypted, so use it only on a trusted office network, as the main README says. Behind HTTPS, enter the full `https://` address.

## What it does

| Page | On the iPhone |
|---|---|
| Overview | Counts, what closes soon, eligibility, sources |
| Tenders | Search, all filters, details, conditions with evidence, documents, history, Excel export |
| | Decide Bid or No bid, assign, review a condition, add a document, check again, merge duplicates |
| Ask | The assistant, prepared files, earlier conversations |
| Pre-bid | Edit, verify, approve, submit, record the reply, reject |
| Daily collection | Today's portals, nothing new, report a problem, record a tender by hand |
| Morning bot | Results, start, stop |
| Sources, credentials, notifications | View. Check a source now, verify or reject evidence, send again |

Role rules are the server's own. The app only hides buttons a role can't use.

**Still on the computer:** Excel imports, keywords, feed set-up, bot consent, correcting or amending a condition, pasting tender tables, uploading certificates, and the Google API key. Web searches open in Safari. The app does not send push notifications, because the server has no push service.

## Try it on Windows first

Install Flutter 3.50.4, open a terminal in this folder:

```
flutter pub get
flutter analyze
flutter test
```

To look at it in Chrome (testing only, because it switches off a browser protection in that one window):

```
flutter create --platforms=web .
flutter run -d chrome --web-browser-flag=--disable-web-security
```

For safe data to test with, run `scripts/docker/demo.bat` of the main project (it needs the Docker set-up). It creates demo users and synthetic tenders.

Keep the repository private: `test/fixtures` lists your portals and the names of your company documents. It holds no passwords or files.

## Where things are

- `lib/api.dart` server calls, `lib/session.dart` sign-in and roles, `lib/screens/` one file per page
- `test/` tests that use answers recorded from the real server's demo data
- `tool/setup_ios.sh` creates the iPhone project, with name, icon and permission texts
- `.github/workflows/ios.yml` checks the code and builds the app
