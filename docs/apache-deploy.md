# Deploy Flutter Web ke Apache

Dokumen ini menjelaskan 2 skenario:
- **Root domain** (contoh: `https://nusagraha.rpn.co.id/`)
- **Subpath** (contoh: `http://localhost/nusagraha/`)

## A) Deploy di root domain (contoh: `https://nusagraha.rpn.co.id/`)

### 1) Build Flutter Web (base path `/`)

```bash
flutter clean
flutter pub get
flutter build web --release --base-href /
```

Catatan:
- Output build ada di `build/web/`.
- File `.htaccess` dari `web/.htaccess` akan ikut tercopy ke `build/web/.htaccess`.

### 2) Upload hasil build ke DocumentRoot website

Yang di-upload adalah **isi folder** `build/web/` (bukan foldernya saja), sehingga di server ada:
- `index.html`
- `main.dart.js`
- `assets/`
- `.htaccess`
- dll

## B) Deploy di subpath (contoh: `http://localhost/nusagraha/`)

### 1) Build Flutter Web dengan base path `/nusagraha/`

```bash
flutter clean
flutter pub get
flutter build web --release --base-href /nusagraha/
```

### 2) Taruh hasil build di Apache

Pilih salah satu:

#### Opsi 1 (paling gampang): copy ke DocumentRoot

Misal XAMPP:
- DocumentRoot: `C:\xampp\htdocs\`

Copy folder:
- dari: `C:\src\nusagraha - dev\build\web\`
- ke: `C:\xampp\htdocs\nusagraha\`

Lalu akses:
- `http://localhost/nusagraha/`

#### Opsi 2: pakai Alias (tanpa copy)

Edit Apache config (mis. `httpd.conf` atau `httpd-vhosts.conf`) dan tambah:

```apacheconf
Alias /nusagraha "C:/src/nusagraha - dev/build/web"

<Directory "C:/src/nusagraha - dev/build/web">
    Options Indexes FollowSymLinks
    AllowOverride All
    Require all granted
</Directory>
```

Restart Apache, lalu akses:
- `http://localhost/nusagraha/`

## C) Pastikan Apache mengizinkan `.htaccess` + rewrite

### 1) Enable `mod_rewrite`

Di `httpd.conf`, pastikan ini aktif (tidak diawali `#`):

```apacheconf
LoadModule rewrite_module modules/mod_rewrite.so
```

### 2) AllowOverride

Untuk folder target (contoh `htdocs` atau folder site kamu), pastikan:

```apacheconf
AllowOverride All
```

Ini dibutuhkan supaya aturan SPA fallback di `.htaccess` bekerja (deep link tidak 404).

## D) Troubleshooting cepat

- **Halaman blank / console error 404 `main.dart.js`**: hampir pasti `base href` salah.
  - Root domain → `--base-href /`
  - Subpath `/nusagraha/` → `--base-href /nusagraha/`
- **Refresh di route dalam jadi 404**: `.htaccess` belum kebaca (AllowOverride belum All atau mod_rewrite belum aktif).
- **Cache “nyangkut” setelah update**: hard refresh (Ctrl+F5) atau clear site data; `index.html` dan `flutter_service_worker.js` sudah diset no-cache via `.htaccess`.


