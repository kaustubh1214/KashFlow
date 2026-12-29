# KashFlow

An Android expense tracker for India that fills itself in from bank SMS and UPI
app notifications. The full plan is in [PLAN.md](PLAN.md).

## Build the APK for free

1. Push this folder to a GitHub repo.
2. Every push runs the tests under **Actions > Check**.
3. For an APK, either:
   - **Codemagic:** add the repo, choose `codemagic.yaml`, press **Start new
     build**, and download `app-release.apk`.
   - **GitHub:** every push to `main` builds one. Open the finished run under
     **Actions > Check** and download `kashflow-apk`.

Test builds are signed with a temporary key, so uninstall the old one before
installing a new one. Payments can be imported again from your SMS.

## Check the message rules without Flutter

    node tools/check_rules.mjs

To support another bank, add its sender name and any new wording to
`assets/rules/rules.json`, and a sample message to `test/fixtures/messages.json`.
Change every name, account number, UPI ID and reference number in it first.
