# Cổ trấn Huy Châu v2.0 — Bản đồ 3D (Blender 5.3.1 + Godot 4.8)

Bản đồ 3D tương tác cổ trấn phong cách Huy Châu (Vụ Nữ Châu / Giang Nam), hỗ trợ **Hoàng hôn rực lửa ↔ Đêm giờ xanh** chuyển mượt theo thời gian thực, gương nước phản chiếu Fresnel (`Planar Reflection`), **tối ưu đa nền tảng** cho **Android**, **Windows** và **Linux** trên Godot 4.8 (`GL Compatibility / GLES3`).

## Tính năng theo từng hệ điều hành

### Android (Mobile / Cảm ứng)
- **Tự động căn Safe Area** tránh tai thỏ/camera đục lỗ & thanh điều hướng cử chỉ.
- **Giữ sáng màn hình** khi khám phá + **nút Back Android thông minh** (mở HUD nếu đang ẩn → thoát `1P/3P` về `Tour` → thoát ứng dụng).
- **Cụm điều khiển cảm ứng lớn dễ bấm:** Joystick ảo (`156×156`), nút **Nhảy**, nút bật/tắt **Chạy nhanh**, vuốt 1 ngón xoay góc nhìn, **pinch 2 ngón phóng to/thu nhỏ**.
- **Xoay ngang/dọc linh hoạt** (`window/handheld/orientation=6` / `SCREEN_SENSOR`), tự co giãn gương nước `refl_vp` theo tỉ lệ màn hình.
- Gọn nhẹ VRAM (`import_etc2_astc=true`; texture cảnh nén VRAM `compress/mode=2`, `mipmaps/generate=true`, riêng icon trong `assets/icons/` giữ lossless `compress/mode=0`).

### Windows & Linux (Desktop / Chuột + Bàn phím)
- **Giao diện sạch gọn:** tự động **ẩn joystick & nút cảm ứng** mặc định (có nút **`Cảm ứng`** trên thanh trên nếu dùng màn hình cảm ứng).
- **Khóa chuột FPS chuẩn PC (`Pointer Lock`)** khi click vào vùng 3D ở chế độ `1P`/`3P` (kèm chấm tâm nhỏ ở `1P`), thả chuột bằng **`Esc`** hoặc **`Tab`**.
- **Phím tắt đầy đủ:**
  | Phím | Chức năng |
  | :--- | :--- |
  | `WASD` / mũi tên | Di chuyển |
  | `Shift` | Chạy nhanh |
  | `Space` | Nhảy |
  | `Click` / `Esc` | Khóa / thả chuột FPS (`1P`/`3P`) |
  | `1` – `6` | Chuyển nhanh 6 góc quay giống video |
  | `Tab` | Đổi chế độ `1P` / `3P` / `Tour` |
  | `N` | Chuyển mượt Hoàng hôn ↔ Đêm |
  | `G` | Đổi mức đồ họa `Cao` ↔ `Nhẹ` |
  | `M` | Bật / tắt âm thanh môi trường |
  | `H` | Thu gọn / mở thanh HUD |
  | `T` | Đổi giao diện HUD `Sakura` (sáng, nhẹ — mặc định) ↔ `Tối` |
  | `F11` / `Alt+Enter` | Toàn màn hình |

## Giao diện HUD
- **`UI: Sakura`** (mặc định): kính mờ hồng kem, chữ tím mận dễ đọc, thanh trượt & joystick đồng bộ tông hoa anh đào.
- **`UI: Tối`**: HUD cổ điển nền tối viền hổ phách. Đổi bằng nút `UI:` trên thanh trên hoặc phím `T`, lựa chọn được ghi nhớ giữa các lần chạy.

## Chế độ Đồ họa kép
- **`Đồ họa: Cao`**: Phản chiếu gương mặt nước thời gian thực (`Planar Reflection`), đổ bóng mặt trời, đèn ấm cục bộ, Glow, đom đóm & cánh hoa rơi.
- **`Đồ họa: Nhẹ`**: Phản chiếu giải tích siêu nhẹ, tắt shadow, `warm_lights`, glow, particles & MSAA (vẫn giữ đèn lồng nhân vật ở góc `3P`) — phù hợp điện thoại yếu & tiết kiệm pin.

## Build tự động trên GitHub Actions (Windows, Linux, Android)
Workflow [.github/workflows/build.yml](.github/workflows/build.yml) tự động:
1. Tải **Godot `4.8-stable`** & export templates chính thức từ `godotengine/godot-builds` kèm **xác thực SHA512**.
2. Kiểm tra `--import` & `--check-only` trước khi xuất.
3. Đóng gói cả 3 nền tảng:
   - `CoTranHuyChau-windows-x86_64.zip` (file `.exe` đã nhúng PCK)
   - `CoTranHuyChau-linux-x86_64.tar.gz` (binary `.x86_64` nhúng PCK + file `.desktop` + icon)
   - `CoTranHuyChau-android.apk` (`arm64-v8a` + `armeabi-v7a`)
4. Upload Artifacts (lưu 30 ngày) và tự tạo **GitHub Release** khi push tag `v*` (ví dụ `git tag v2.0.0 && git push origin v2.0.0`).

> **Ký release Android APK (bắt buộc khi push tag `v*`):** vào `Settings → Secrets and variables → Actions` trên GitHub thêm đủ 3 secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`. Với push nhánh/PR thông thường chưa đặt secrets, CI tự tạo debug keystore tạm để xuất `.apk` cài thử; **khi cấu hình thiếu 1–2 secret hoặc push tag `v*` mà thiếu secrets, CI sẽ fail để tuyệt đối không xuất bản APK debug lên GitHub Release.**
>
> **Lưu ý Linux `.desktop`:** file `CoTranHuyChau.desktop` đi kèm gói `.tar.gz` trỏ `Icon=cotranhuychau`; để trình khởi chạy hiện icon, copy `icon.png` vào `~/.local/share/icons/hicolor/512x512/apps/cotranhuychau.png` (hoặc đặt đường dẫn tuyệt đối).

## Chạy cục bộ từ mã nguồn
```bash
godot --path godot_project
# Test giao diện Android trên máy tính:
godot --path godot_project -- --simulate-mobile
```

## Bản quyền tài nguyên
- PBR textures (1K, xác thực MD5 trong `assets_src/polyhaven/manifest.json`): **Poly Haven (CC0)**.
- Biển hiệu chữ Hán (`Noto Sans CJK SC`), hoa lá/sen/liễu/dù/đèn cá chép, 3D scene (`town_map.blend`) và âm thanh môi trường (`ambient_huizhou.ogg`): tạo nội bộ bằng Python/PIL/numpy/Blender 5.3.1.
