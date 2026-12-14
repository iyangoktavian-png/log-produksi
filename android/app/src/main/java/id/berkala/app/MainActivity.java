package id.berkala.app;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.widget.FrameLayout;
import android.widget.Toast;

import androidx.core.content.FileProvider;
import androidx.webkit.WebViewAssetLoader;
import androidx.webkit.WebViewClientCompat;

import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStream;

public class MainActivity extends Activity {
    private static final int FILE_CHOOSER_REQUEST = 1001;
    private static final int SAVE_PDF_REQUEST = 1002;
    private static final int CAMERA_CAPTURE_REQUEST = 1003;
    private static final int SAVE_IMAGE_REQUEST = 1004;
    private WebView webView;
    private WebViewAssetLoader assetLoader;
    private ValueCallback<Uri[]> uploadMessage;
    private byte[] pendingPdfBytes;
    private byte[] pendingImageBytes;
    private String pendingImageName = "Poster-BERKALA.jpg";
    private String pendingPdfName = "Laporan-BERKALA.pdf";
    private Uri pendingCameraUri;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        assetLoader = new WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", new WebViewAssetLoader.AssetsPathHandler(this))
            .build();

        FrameLayout root = new FrameLayout(this);
        webView = new WebView(this);
        root.addView(webView, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT
        ));
        setContentView(root);

        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(true);
        settings.setLoadsImagesAutomatically(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(true);
        settings.setJavaScriptCanOpenWindowsAutomatically(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setSafeBrowsingEnabled(true);
        webView.addJavascriptInterface(new BerkalaAndroidBridge(), "BerkalaAndroid");

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(
                WebView view,
                ValueCallback<Uri[]> filePathCallback,
                FileChooserParams fileChooserParams
            ) {
                if (uploadMessage != null) {
                    uploadMessage.onReceiveValue(null);
                    uploadMessage = null;
                }
                uploadMessage = filePathCallback;
                try {
                    if (filePathParamsWantsCamera(fileChooserParams)) {
                        Intent camera = new Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE);
                        if (camera.resolveActivity(getPackageManager()) != null) {
                            File cameraDir = new File(getCacheDir(), "berkala-camera");
                            if (!cameraDir.exists() && !cameraDir.mkdirs()) {
                                throw new IllegalStateException("Tidak dapat menyiapkan penyimpanan foto.");
                            }
                            File photo = File.createTempFile("berkala-camera-", ".jpg", cameraDir);
                            pendingCameraUri = FileProvider.getUriForFile(
                                MainActivity.this, getPackageName() + ".fileprovider", photo
                            );
                            camera.putExtra(android.provider.MediaStore.EXTRA_OUTPUT, pendingCameraUri);
                            camera.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                            startActivityForResult(camera, CAMERA_CAPTURE_REQUEST);
                            return true;
                        }
                    }
                    Intent intent = fileChooserParams.createIntent();
                    startActivityForResult(intent, FILE_CHOOSER_REQUEST);
                    return true;
                } catch (ActivityNotFoundException e) {
                    uploadMessage = null;
                    pendingCameraUri = null;
                    Toast.makeText(MainActivity.this, "Kamera atau pemilih foto tidak tersedia.", Toast.LENGTH_LONG).show();
                    return false;
                } catch (Exception e) {
                    uploadMessage = null;
                    pendingCameraUri = null;
                    Toast.makeText(MainActivity.this, "Tidak dapat membuka kamera: " + e.getMessage(), Toast.LENGTH_LONG).show();
                    return false;
                }
            }
        });

        webView.setWebViewClient(new WebViewClientCompat() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                return assetLoader.shouldInterceptRequest(request.getUrl());
            }

        });

        if (savedInstanceState == null) {
            webView.loadUrl("https://appassets.androidplatform.net/assets/index.html");
        } else {
            webView.restoreState(savedInstanceState);
        }
    }

    private boolean filePathParamsWantsCamera(WebChromeClient.FileChooserParams params) {
        if (!params.isCaptureEnabled()) return false;
        String[] types = params.getAcceptTypes();
        if (types == null || types.length == 0) return true;
        for (String type : types) {
            if (type == null || type.trim().isEmpty() || type.startsWith("image/") || type.equals("*/*")) return true;
        }
        return false;
    }

    public final class BerkalaAndroidBridge {
        @JavascriptInterface
        public void savePdf(String base64, String fileName) {
            try {
                pendingPdfBytes = Base64.decode(base64, Base64.DEFAULT);
                if (pendingPdfBytes == null || pendingPdfBytes.length == 0) {
                    throw new IllegalArgumentException("PDF kosong.");
                }
                pendingPdfName = safePdfName(fileName);
                runOnUiThread(() -> {
                    Toast.makeText(MainActivity.this, "Membuka lokasi penyimpanan PDF…", Toast.LENGTH_SHORT).show();
                    Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    intent.setType("application/pdf");
                    intent.putExtra(Intent.EXTRA_TITLE, pendingPdfName);
                    try {
                        startActivityForResult(intent, SAVE_PDF_REQUEST);
                    } catch (ActivityNotFoundException | SecurityException e) {
                        pendingPdfBytes = null;
                        Toast.makeText(MainActivity.this, "Jendela penyimpanan tidak dapat dibuka: " + e.getMessage(), Toast.LENGTH_LONG).show();
                    }
                });
            } catch (IllegalArgumentException e) {
                runOnUiThread(() -> Toast.makeText(MainActivity.this, "Data PDF tidak valid.", Toast.LENGTH_LONG).show());
            }
        }

        @JavascriptInterface
        public void saveImage(String base64, String fileName) {
            try {
                pendingImageBytes = Base64.decode(base64, Base64.DEFAULT);
                if (pendingImageBytes == null || pendingImageBytes.length == 0) throw new IllegalArgumentException("Gambar kosong.");
                pendingImageName = safeImageName(fileName);
                runOnUiThread(() -> {
                    Toast.makeText(MainActivity.this, "Membuka lokasi penyimpanan poster…", Toast.LENGTH_SHORT).show();
                    Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    intent.setType("image/jpeg");
                    intent.putExtra(Intent.EXTRA_TITLE, pendingImageName);
                    try { startActivityForResult(intent, SAVE_IMAGE_REQUEST); }
                    catch (ActivityNotFoundException | SecurityException e) {
                        pendingImageBytes = null;
                        Toast.makeText(MainActivity.this, "Jendela penyimpanan poster tidak dapat dibuka: " + e.getMessage(), Toast.LENGTH_LONG).show();
                    }
                });
            } catch (IllegalArgumentException e) {
                runOnUiThread(() -> Toast.makeText(MainActivity.this, "Data poster tidak valid.", Toast.LENGTH_LONG).show());
            }
        }

        @JavascriptInterface
        public void sharePdf(String base64, String fileName) {
            try {
                byte[] bytes = Base64.decode(base64, Base64.DEFAULT);
                String name = safePdfName(fileName);
                runOnUiThread(() -> sharePdfFile(bytes, name));
            } catch (IllegalArgumentException e) {
                runOnUiThread(() -> Toast.makeText(MainActivity.this, "Data PDF tidak valid.", Toast.LENGTH_LONG).show());
            }
        }
    }

    private String safeImageName(String name) {
        if (name == null || name.trim().isEmpty()) return "Poster-BERKALA.jpg";
        String safe = name.replaceAll("[^A-Za-z0-9._-]", "_");
        if (!safe.toLowerCase().endsWith(".jpg") && !safe.toLowerCase().endsWith(".jpeg")) safe += ".jpg";
        return safe;
    }

    private String safePdfName(String name) {
        if (name == null || name.trim().isEmpty()) return "Laporan-BERKALA.pdf";
        String safe = name.replaceAll("[^A-Za-z0-9._-]", "_");
        if (!safe.toLowerCase().endsWith(".pdf")) safe += ".pdf";
        return safe;
    }

    private void sharePdfFile(byte[] bytes, String name) {
        try {
            File dir = new File(getCacheDir(), "berkala-share");
            if (!dir.exists() && !dir.mkdirs()) throw new Exception("Tidak dapat menyiapkan file sementara.");
            File file = new File(dir, name);
            try (FileOutputStream output = new FileOutputStream(file)) {
                output.write(bytes);
                output.flush();
            }
            Uri uri = FileProvider.getUriForFile(this, getPackageName() + ".fileprovider", file);
            Intent send = new Intent(Intent.ACTION_SEND);
            send.setType("application/pdf");
            send.putExtra(Intent.EXTRA_STREAM, uri);
            send.putExtra(Intent.EXTRA_SUBJECT, name);
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            startActivity(Intent.createChooser(send, "Bagikan laporan BERKALA"));
        } catch (Exception e) {
            Toast.makeText(this, "PDF gagal disiapkan untuk dibagikan: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == CAMERA_CAPTURE_REQUEST) {
            if (uploadMessage != null) {
                Uri[] results = null;
                if (resultCode == RESULT_OK && pendingCameraUri != null) {
                    results = new Uri[] { pendingCameraUri };
                }
                uploadMessage.onReceiveValue(results);
                uploadMessage = null;
            }
            pendingCameraUri = null;
            return;
        }
        if (requestCode == FILE_CHOOSER_REQUEST) {
            if (uploadMessage != null) {
                Uri[] results = WebChromeClient.FileChooserParams.parseResult(resultCode, data);
                uploadMessage.onReceiveValue(results);
                uploadMessage = null;
            }
            return;
        }
        if (requestCode == SAVE_IMAGE_REQUEST) {
            if (resultCode == RESULT_OK && data != null && data.getData() != null && pendingImageBytes != null) {
                try (OutputStream output = getContentResolver().openOutputStream(data.getData())) {
                    if (output == null) throw new Exception("Lokasi penyimpanan tidak tersedia.");
                    output.write(pendingImageBytes);
                    output.flush();
                    Toast.makeText(this, "Poster berhasil disimpan.", Toast.LENGTH_LONG).show();
                } catch (Exception e) {
                    Toast.makeText(this, "Gagal menyimpan poster: " + e.getMessage(), Toast.LENGTH_LONG).show();
                }
            } else if (resultCode == RESULT_CANCELED) {
                Toast.makeText(this, "Penyimpanan poster dibatalkan.", Toast.LENGTH_SHORT).show();
            }
            pendingImageBytes = null;
            return;
        }
        if (requestCode == SAVE_PDF_REQUEST) {
            if (resultCode == RESULT_OK && data != null && data.getData() != null && pendingPdfBytes != null) {
                try (OutputStream output = getContentResolver().openOutputStream(data.getData())) {
                    if (output == null) throw new Exception("Lokasi penyimpanan tidak tersedia.");
                    output.write(pendingPdfBytes);
                    output.flush();
                    Toast.makeText(this, "PDF berhasil disimpan.", Toast.LENGTH_LONG).show();
                } catch (Exception e) {
                    Toast.makeText(this, "Gagal menyimpan PDF: " + e.getMessage(), Toast.LENGTH_LONG).show();
                }
            } else if (resultCode == RESULT_CANCELED) {
                Toast.makeText(this, "Penyimpanan PDF dibatalkan.", Toast.LENGTH_SHORT).show();
            }
            pendingPdfBytes = null;
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    @Override
    protected void onSaveInstanceState(Bundle outState) {
        super.onSaveInstanceState(outState);
        if (webView != null) webView.saveState(outState);
    }

    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) webView.goBack();
        else super.onBackPressed();
    }

    @Override
    protected void onDestroy() {
        if (uploadMessage != null) {
            uploadMessage.onReceiveValue(null);
            uploadMessage = null;
        }
        if (webView != null) {
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }
}