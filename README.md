# Cổ trấn Huy Châu v2.2 — Bản đồ 3D (Blender 5.3.1 + Godot 4.8)

Bản đồ 3D tương tác cổ trấn phong cách Huy Châu (Vụ Nữ Châu / Giang Nam), hỗ trợ **Hoàng hôn rực lửa ↔ Đêm giờ xanh** chuyển mượt theo thời gian thực, gương nước phản chiếu Fresnel (`Planar Reflection`), **giao diện & bộ nhận diện riêng cho từng hệ điều hành** (**Windows**, **Linux**, **Android**) trên Godot 4.8 (`GL Compatibility / GLES3`).

## Bộ nhận diện, Logo & Icon v2.2
- **Biểu tượng thiết kế riêng (`godot_project/assets/icons/`):** `logo_emblem.png` (gắn trong HUD từng OS), `splash_logo.png` (màn hình khởi động), `icon.png`.
- **Bộ 17 icon UI vector riêng (`godot_project/assets/icons/ui/`):** PNG `96×96` RGBA sắc nét (nén lossless `compress/mode=0`), tự đổi sắc độ theo chủ đề `Sakura` / `Tối` (bao gồm cả nút xoay màn hình và biểu tượng ngày/đêm, điều khiển di chuyển, cài đặt).
- **Windows:** `app_windows.ico` đa kích thước **7 khung 32-bit** (`16, 24, 32, 48, 64, 128, 256 px`), nhúng trực tiếp cùng version metadata (`2.2.0.0`) vào `CoTranHuyChau.exe`.
- **Linux:** bộ `hicolor` đầy đủ **5 cỡ** (`48, 64, 128, 256, 512 px`) dưới `assets_src/icons/linux/hicolor/`, đóng gói kèm `install.sh` / `uninstall.sh` / `run.sh`. Loại bỏ `assets/icons/app_windows.ico` khỏi PCK (`exclude_filter`) để gọn gói cài đặt.
- **Android:** `main_192.png` + adaptive icon 432×432 (`icon_android_fg.png`, `icon_android_bg.png`, và **`icon_android_monochrome.png`** cho Android 13+ themed icons), `versionCode=220` / `versionName="2.2.0"`. Loại bỏ `assets/icons/app_windows.ico` khỏi APK (`exclude_filter`) để tiết kiệm ~117 KB.

## Giao diện & tối ưu thực tế theo từng hệ điều hành

### Windows — Fluent / Mica Desktop UI
- **Bố cục:** Brand chip góc trái trên (logo + badge `WIN`), cụm tiện ích góc phải trên (FPS, `F11`, Ẩn HUD), **Bottom Dock** nổi căn giữa (đổi chế độ `1P` / `3P` / `Tour`, Hoàng hôn/Đêm, Auto Tour, nút `Cài đặt [F2]`), và **right Inspector Flyout** (`F2`) gồm 6 thẻ preset phím số, thanh thời gian, Render Scale, giới hạn FPS, VSync, MSAA/Chất lượng, âm lượng và độ nhạy chuột.
- **Tối ưu GPU thực tế (`OsProfile`):** tự phát hiện GPU tích hợp (Intel/UHD/llvmpipe) hay GPU rời — `refl_scale` `0.42`/`0.50`, `refl_cap` `512`/`640`, `refl_interval` `3`/`2`, `shadow_size` `2048`, `render_scale` `0.90`/`1.0`, MSAA tắt/`2X`, đom đóm `48`/`64`, cánh hoa `24`/`34`.
- **Gói phát hành:** `CoTranHuyChau-windows-x86_64.zip` gồm `CoTranHuyChau.exe` (đã nhúng `.ico` 7 khung + metadata qua `rcedit-x64.exe` v2.0.0), `CoTranHuyChau.pck` (giữ cạnh `.exe`), `icon.png`, `README.md`.

### Linux — GNOME 46 / Libadwaita Desktop UI
- **Bố cục:** **HeaderBar dạng viên thuốc** nổi trên giữa (logo, nhãn `Wayland`/`X11`, bộ chọn `1P | 3P | Tour`, nút mở menu), **thanh dọc scene rail bên trái** (`01–06` + Auto Tour), **Popover menu** góc phải trên (`F2` — thông tin GPU/display server, Chất lượng, Render Scale, Ánh sáng, Âm thanh, FPS cap, Theme), và thanh trạng thái phím tắt mảnh ở đáy.
- **Tối ưu GPU & Display Server:** tự nhận diện `Wayland`/`X11` và iGPU Intel/Mesa — `refl_scale` `0.36`/`0.44`, `refl_cap` `448`/`576`, `refl_interval` `4`/`2`, `shadow_size` `1024`/`2048`, `render_scale` `0.85`/`1.0`, MSAA tắt/`2X`, đom đóm `40`/`58`, cánh hoa `20`/`30`, cap `60 FPS`, VSync bật.
- **Cài đặt & gỡ sạch từ gói `.tar.gz`:**
  ```bash
  tar -xzf CoTranHuyChau-linux-x86_64.tar.gz -C ~/Games/CoTranHuyChau
  cd ~/Games/CoTranHuyChau
  ./run.sh        # Chạy trực tiếp (hoặc ./CoTranHuyChau.x86_64)
  ./install.sh    # Cài icon hicolor (48–512) & ~/.local/share/applications/cotranhuychau.desktop
  ./uninstall.sh  # Gỡ đúng các file icon và .desktop đã cài (giữ nguyên thư mục game)
  ```
  Gói vẫn kèm `CoTranHuyChau.desktop` và `icon.png` cho người dùng muốn tích hợp thủ công.

### Android — Material You Touch-First Mobile UI (v2.2)
- **Mặc định ngang (`userLandscape` / `sensorLandscape`):** `project.godot` đặt `window/handheld/orientation=4` (`SCREEN_SENSOR_LANDSCAPE`), được Godot 4.8 ánh xạ sang Android `screenOrientation=11` (`userLandscape` — mở ngang ngay cả khi khóa xoay hệ thống, cho phép lật 180° khi bật tự xoay; **CI chấp nhận `{6, 11}` (`sensorLandscape`/`userLandscape`) và chặn hồi quy về `fullUser`/`13`, `portrait`/`1`, `sensor`/`4`, `user`/`3` hoặc thiếu**).
- **Nút Xoay màn hình trong ứng dụng:** cho phép chuyển đổi nhanh giữa ngang và dọc ngay trên HUD mà không cần đổi cài đặt hệ thống.
- **Tỉ lệ DP vật lý thực (`412dp` short-side scaling):** kích thước chữ, nút bấm và khoảng cách tự quy đổi theo mật độ điểm ảnh thực (giữ vùng chạm tối thiểu `>= 44dp`, hiển thị chuẩn trên cả màn hình dọc `412dp` lẫn ngang `412dp`).
- **Bố cục thích ứng ngang/dọc:** ưu tiên mở rộng vùng nhìn 3D (không có thanh full-width): pill thương hiệu/cảnh góc trái trên (`44dp`), cụm nút tròn **17 icon vector UI** góc phải trên (`44×44dp` ngang / `42×42dp` dọc: Ngày/Đêm, Xoay màn hình, Cài đặt, Ẩn HUD), **`TouchJoystick`** `132×132dp` góc trái dưới (`1P`/`3P`), cụm nút tròn công thái học góc phải dưới (Nhảy, Chạy nhanh, đổi chế độ), và thanh capsule căn giữa đáy ở chế độ `Tour` (`1P | 3P | Tour` + `Góc & Đèn`). Khi xoay **ngang**, bảng điều khiển mở dạng **modal 2 cột** gọn thấp (`<= 620dp × <= 324dp`); khi xoay **dọc**, bảng mở dạng **slide-up Bottom Sheet** 1 cột ôm khít nội dung.
- **Tiện ích mobile:** tự căn **Safe Area** (tai thỏ/cử chỉ, kể cả lỗ đục camera cạnh trái khi cầm ngang), giữ sáng màn hình, **nút Back thông minh** (đóng modal/Bottom Sheet → mở HUD → thoát `1P`/`3P` về `Tour` → thoát ứng dụng), **phản hồi rung (haptics `Input.vibrate_handheld(16)`, bật/tắt trong bảng điều khiển)**, vuốt 1 ngón xoay góc nhìn, **pinch 2 ngón phóng to/thu nhỏ**.
- **Tối ưu nhiệt & pin TBDR:** `refl_scale=0.30`, `refl_cap=360`, `refl_interval=5`, `shadow_size=1024`, `render_scale=0.85`, MSAA tắt, đom đóm `28`, cánh hoa `16`, cap `60 FPS`, VSync bật; texture cảnh nén ETC2/ASTC (`import_etc2_astc=true`, `compress/mode=2`, `mipmaps/generate=true`), riêng icon trong `assets/icons/` (kể cả 17 icon `assets/icons/ui/`) giữ lossless (`compress/mode=0`).

## Phím tắt (Desktop: Windows & Linux)
| Phím | Chức năng |
| :--- | :--- |
| `WASD` / mũi tên | Di chuyển |
| `Shift` | Chạy nhanh |
| `Space` | Nhảy |
| `Click` / `Esc` | Khóa chuột FPS (`1P`/`3P`); `Esc` theo thứ tự: thả chuột → đóng panel → mở lại HUD |
| `1` – `6` | Chuyển nhanh 6 góc quay giống video |
| `Tab` | Đổi chế độ `1P` / `3P` / `Tour` |
| `F2` | Mở / đóng Inspector (Windows), Popover (Linux) hoặc Bottom Sheet (Android) |
| `N` | Chuyển mượt Hoàng hôn ↔ Đêm |
| `G` | Đổi mức đồ họa `Cao` ↔ `Nhẹ` |
| `M` | Bật / tắt âm thanh môi trường |
| `H` | Thu gọn / mở HUD |
| `T` | Đổi giao diện HUD `Sakura` (sáng, nhẹ — mặc định) ↔ `Tối` |
| `F11` / `Alt+Enter` | Toàn màn hình |

## Giao diện & Chủ đề HUD
- **`Sakura`** (mặc định): kính mờ hồng kem đạt chuẩn tương phản WCAG AA, chữ tím mận dễ đọc, thanh trượt & joystick đồng bộ tông hoa anh đào.
- **`Tối`**: nền xanh đêm viền vàng hổ phách cổ điển Huy Châu. Chuyển nhanh bằng phím `T` hoặc trong menu, lựa chọn được lưu tự động (`user://pctg_settings.cfg`).

## Chế độ Đồ họa kép
- **`Đồ họa: Cao`**: Phản chiếu gương mặt nước thời gian thực (`Planar Reflection`), đổ bóng mặt trời, đèn ấm cục bộ, Glow, đom đóm & cánh hoa rơi.
- **`Đồ họa: Nhẹ`**: Phản chiếu giải tích siêu nhẹ, tắt shadow, `warm_lights`, glow, particles & MSAA (vẫn giữ đèn lồng nhân vật ở góc `3P`) — phù hợp máy yếu & tiết kiệm pin.

## Build tự động trên GitHub Actions (Windows, Linux, Android)
Workflow [.github/workflows/build.yml](.github/workflows/build.yml) chạy trên các action Node.js 24 và giữ nguyên toàn bộ chốt bảo mật (`permissions: contents: read` ở cấp workflow, `contents: write` chỉ ở job `release`, ghim toàn bộ 8 bước action / 6 action khác nhau bằng commit SHA 40 ký tự, `persist-credentials: false`, `umask 077`, kiểm tra SHA512 Godot `4.8-stable` + templates, từ chối secret thiếu 1–2/3 hoặc release debug trên tag `v*`, `apksigner verify --print-certs`, dọn keystore & Wine tạm với `if: always()`):
1. Chạy `--import` và `--check-only` cho **cả 7 script GDScript** (`os_profile.gd`, `theme_tokens.gd`, `touch_joystick.gd`, `hud_windows.gd`, `hud_linux.gd`, `hud_android.gd`, `main.gd`).
2. **Windows:** cài Wine (`WINEDLLOVERRIDES=mscoree,mshtml=`), tải `rcedit-x64.exe` `v2.0.0` và **xác thực SHA256** (`3e7801db1a5edbec91b49a24a094aad776cb4515488ea5a4ca2289c400eade2a`) trước mỗi lần chạy để nhúng `app_windows.ico` + metadata phiên bản `2.2.0.0` vào `CoTranHuyChau.exe` (yêu cầu `binary_format/embed_pck=false` trong `export_presets.cfg`; CI từ chối chạy `rcedit` nếu phát hiện PCK nhúng đuôi `GDPC`), sau đó chạy bản vá & tự kiểm chứng PE `RT_GROUP_ICON` (trỏ `GODOT_ICON` về id `0` 7 khung đúng `dwBytesInRes`/`wPlanes=1`/`wBitCount=32`), kiểm tra header `MZ`/`GDPC`, kèm `CoTranHuyChau.pck`, `icon.png`, `README.md`.
3. **Linux:** đóng gói `CoTranHuyChau.x86_64` (đã loại `assets/icons/app_windows.ico` qua `exclude_filter`), `hicolor/` (5 cỡ `48–512`), `run.sh`, `install.sh`, `uninstall.sh`, `CoTranHuyChau.desktop`, `icon.png`, `README.md`.
4. **Android:** xuất `CoTranHuyChau-android.apk` (`arm64-v8a` + `armeabi-v7a`, `versionCode=220`, `versionName="2.2.0"`, đã loại `assets/icons/app_windows.ico` qua `exclude_filter`), xác minh chữ ký bằng `apksigner verify --print-certs`, và **kiểm tra `aapt2 dump badging` + `aapt2 dump xmltree AndroidManifest.xml`** bắt buộc `versionCode='220'`, `versionName='2.2.0'` và `screenOrientation` thuộc `{6, 11}` (`sensorLandscape` / `userLandscape` — Godot 4.8 xuất `userLandscape=11`, từ chối `fullUser`/`13`, `portrait`/`1`, `sensor`/`4`, `user`/`3` hoặc thiếu).
5. Upload Artifacts (30 ngày) và tự tạo **GitHub Release** khi push tag `v*` (ví dụ `git tag v2.2.0 && git push origin v2.2.0`) kèm đủ 3 secret `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`.

## Chạy & thử nghiệm giao diện từng OS từ mã nguồn
```bash
godot --path godot_project
# Xem trước HUD từng hệ điều hành (chỉ khả dụng ở bản debug):
godot --path godot_project -- --ui-profile=windows
godot --path godot_project -- --ui-profile=linux
godot --path godot_project -- --ui-profile=android --open-panel
godot --path godot_project -- --ui-profile=windows --hud-theme=dark --open-panel
```

## Bản quyền tài nguyên
- PBR textures (1K, xác thực MD5 trong `assets_src/polyhaven/manifest.json`): **Poly Haven (CC0)**.
- Bộ logo/icon v2.2 (bao gồm 17 icon UI vector `assets/icons/ui/`), biển hiệu chữ Hán (`Noto Sans CJK SC`), hoa lá/sen/liễu/dù/đèn cá chép, 3D scene (`town_map.blend`) và âm thanh môi trường (`ambient_huizhou.ogg`): tạo nội bộ bằng Python/PIL/numpy/Blender 5.3.1.
