# Kunci tanda tangan APK BERKALA

APK debug dibuat otomatis untuk pengujian. APK release harus ditandatangani dengan kunci milik pemilik aplikasi. Kunci ini diperlukan lagi setiap kali menerbitkan pembaruan aplikasi dengan identitas yang sama.

## Buat keystore di komputer pemilik

Pasang JDK 17, lalu jalankan PowerShell:

```powershell
keytool -genkeypair -v -keystore berkala-release.jks -alias berkala -keyalg RSA -keysize 4096 -validity 10000
```

Simpan file `berkala-release.jks`, password keystore, alias, dan password key di tempat aman. Jangan unggah file keystore ke repository atau kirim password melalui chat.

## Tambahkan GitHub Actions secrets

Buka repository GitHub → Settings → Secrets and variables → Actions → New repository secret. Tambahkan empat secret:

- `BERKALA_KEYSTORE_BASE64`: isi Base64 dari file keystore. Di PowerShell, jalankan:
  ```powershell
  [Convert]::ToBase64String([IO.File]::ReadAllBytes("berkala-release.jks")) | Set-Clipboard
  ```
  Lalu tempel hasil clipboard sebagai nilai secret.
- `BERKALA_KEYSTORE_PASSWORD`: password keystore.
- `BERKALA_KEY_ALIAS`: alias, misalnya `berkala`.
- `BERKALA_KEY_PASSWORD`: password key.

Setelah keempat secret tersimpan, jalankan workflow **Build BERKALA Android APK** dari tab Actions. Workflow akan mengunggah APK debug contoh dan APK release bertanda tangan sebagai dua artifact terpisah.

**Penting:** Jangan membuat keystore baru untuk setiap rilis. Jika file keystore hilang, pembaruan APK tidak dapat ditandatangani dengan identitas yang sama dan Android dapat menolak pembaruan di atas instalasi sebelumnya.
