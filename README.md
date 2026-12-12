# Scan tài liệu v1.6 (Flutter)

Quét giấy tờ (tự tìm viền, nắn phẳng), bộ lọc, quản lý trang, thẻ ID/CCCD lên A4, ký tên, OCR tiếng Việt offline, xuất PDF nhẹ hoặc PDF tìm kiếm được.

## Mới ở v1.6
- **Khôi phục từ file** chọn được cả bản sao lưu (.zip), file PDF và ảnh (JPG, PNG, WebP, BMP) đã lưu trong máy. Mỗi PDF thành một tài liệu, các ảnh đã chọn gộp thành một tài liệu.
- **Nhập ảnh / Nhập PDF** ngay ở trang chủ: chọn file hoặc hình có sẵn từ thư mục/thư viện của điện thoại. Hàng nút ở trang chủ được căn lại thành 3 nút đều nhau (Nhập ảnh, Nhập PDF, Thẻ ID / CCCD).
- **Chèn hình (logo, dấu mộc)** giống chữ ký: nút "Chèn hình" ở mỗi trang. Chọn ảnh từ máy, kéo đặt vị trí, chỉnh cỡ, có thể chèn nhiều hình trên một trang, tuỳ chọn "Xoá nền trắng" cho dấu mộc/logo chụp trên giấy, và "Áp dụng cho tất cả trang". Hình là lớp phủ, được in vào PDF và JPG khi xuất, và được giữ khi sao lưu, gộp, tách tài liệu.
- CSDL nâng lên phiên bản 3 (thêm bảng `overlays`, tự nâng cấp từ v1.5, không mất dữ liệu).

## Mới ở v1.3
- **PDF tìm kiếm được**: OCR trên máy rồi chèn lớp chữ vô hình đúng vị trí, mở bằng trình đọc PDF là tìm/sao chép được chữ.
- **Ký tên**: vẽ chữ ký một lần, kéo đặt vào từng trang, chỉnh cỡ. Chữ ký là lớp phủ (không sửa ảnh gốc), được in vào PDF và ảnh JPG khi xuất.
- **Chữ mờ đóng dấu** (watermark, hỗ trợ tiếng Việt) khi xuất PDF.
- **Thư mục**: chuyển tài liệu vào thư mục, lọc nhanh bằng chip ở trang chủ.
- Ảnh thu nhỏ/nén dùng nội suy trung bình nên chữ nét hơn.
- CSDL nâng lên phiên bản 2 (tự nâng cấp từ v1.2, không mất dữ liệu).

## Từ v1.2
APK tách theo CPU, khoá ký cố định, 4 bộ lọc, quản lý trang kéo thả, thẻ ID/CCCD, xoá có hoàn tác, tìm kiếm, chế độ tối.

## Kiến trúc
```
lib/
  models/    scan_doc.dart            # dữ liệu bất biến + enum
  data/      app_database.dart        # SQLite (có migration)
             doc_repository.dart      # nguồn dữ liệu duy nhất (DB + file ảnh)
             settings_store.dart
  services/  overlay_service.dart     # chuẩn bị hình chèn (PNG trong suốt)
             image_jobs.dart          # lọc/xoay/nén/dán chữ ký, chạy trong isolate
             pdf_exporter.dart        # PDF + OCR + chữ ký + watermark
             signature_service.dart, ocr_service.dart
  state/     home_view_model.dart, doc_view_model.dart, app_scope.dart
  ui/        home_page, doc_page, page_manager_page, sign_page, overlay_page,
             signature_pad_page, export_dialog, page_canvas, common
assets/fonts/BeVietnamPro-Regular.ttf  # font tiếng Việt cho PDF (SIL OFL, xem OFL.txt)
```
Luồng một chiều: UI -> ViewModel -> Repository -> (DB/file) -> state mới -> UI vẽ lại.

## Lấy APK (không cần cài Flutter)
1. GitHub -> repository `scan_app` (Private) -> tải TOÀN BỘ nội dung thư mục này lên (gồm `.github/`, `ci/`, `assets/`).
2. Tab **Actions** -> **Build APK** -> **Run workflow**, chờ 5-10 phút.
3. Mở lần chạy xong -> **Artifacts** -> tải `scan-app-apk` -> giải nén -> cài `app-arm64-v8a-release.apk`.

## Lưu ý
- Cài đè lên v1.2 được (cùng khoá ký). Nếu đang dùng v1.1 thì gỡ đi trước và xuất PDF những tài liệu cần giữ.
- `ci/debug.keystore` chỉ dùng cho app cá nhân. Giữ repository ở chế độ Private.
- OCR chạy hoàn toàn trên máy, không gửi ảnh ra mạng.
- Chưa có: khoá PDF bằng mật khẩu (thư viện `pdf` không có sẵn mã hoá).
