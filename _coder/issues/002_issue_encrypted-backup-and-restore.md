---
title: Encrypted backup and restore that people can actually use
description: Export writes unencrypted files to the app's temp folder and there is no restore. Losing or changing the phone loses every record.
status: open
createdDate: 2026-11-25
modifiedDate: 2026-11-25
---

## Problem

Records live only on the phone, so a lost, broken or replaced phone loses everything. The existing export does not help:

- `_handleExportData` (`lib/features/privacy_firewall/presentation/privacy_vault_center_screen.dart`) calls `DocumentVaultRepository.exportAllData` with `getTemporaryDirectory()`. The output is **unencrypted** JSON plus decrypted PDFs, in a cache folder the user cannot reach and Android may clear. The only feedback is a toast with the path.
- There is no restore.
- The wipe sheet says "export first if you want a copy", which the user cannot really do.

## Wanted

- **Backup:** one encrypted file (for example `swaiva-backup-<date>.swbk`) protected by a passphrase the user chooses (key from a slow KDF, AES-256-GCM, the same primitives as `encrypted_vault.dart`). It holds the database rows and the vault files. Save it through the system file picker (SAF) or the share sheet. Temporary plaintext never touches disk.
- **Restore:** offered in onboarding ("Restore from a backup") and in the Privacy Center. A wrong passphrase gives a clear error and changes nothing. Restore runs the schema migrations on older backups.
- Pairing state, consents and device-specific settings are **not** restored as active: consents must be given again on the new phone (invariant 3 stays append-only; a restored history row is marked as restored).
- Copy: never call the backup "cloud" and never imply Swaiva can recover a forgotten passphrase.

## Done when

- Round-trip test: seed, back up, wipe, restore with the passphrase, and the timeline, trends and Ask answers are identical.
- A wrong passphrase and a truncated file both fail without changing the database.
- No plaintext file is left in temp or cache after backup or restore (test).
- Decision recorded in `docs/DECISIONS.md`.
