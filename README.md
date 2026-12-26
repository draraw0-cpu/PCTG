# Cổ trấn Huy Châu v3.1 — Bản đồ 3D (Blender 5.3.1 + Godot 4.8)

Bản đồ 3D tương tác cổ trấn phong cách Huy Châu (Vụ Nữ Châu / Giang Nam), hỗ trợ **Hoàng hôn rực lửa ↔ Đêm giờ xanh** chuyển mượt theo thời gian thực, gương nước phản chiếu Fresnel (`Planar Reflection`), **không gian nội thất mở thông, 6 cánh cửa bản lề, cầu vòm/sàn dốc vật lý thực, minimap & dịch chuyển nhanh, thuyền chèo được trên ao sen, vật thể tương tác TPS/FPS & âm thanh SFX tạo thủ tục**, cùng **giao diện & bộ nhận diện riêng cho từng hệ điều hành** (**Windows**, **Linux**, **Android**) trên Godot 4.8 (`GL Compatibility / GLES3`).

## Bản sửa lỗi & hoàn thiện v3.1
- **Hốc trà `甜颜蜜屿` mở thông thực sự:** cắt gọn tường & collider `court_north` (`x=[-18.15, -6.25]`), bổ sung sàn gỗ (`sweet_alcove_floor` `WalkDeck_wood`), quầy trà gỗ kèm bình trà gốm & khung cửa đá; cắt gọn `west_wall_mid2` khớp cổng bến sen.
- **Chống đi xuyên 100% vật thể (`134` colliders / `26` `solid_props`):** bổ sung va chạm đầy đủ cho bồn cây bờ đông & tây (tách né cầu vòm), ghế đá, thùng rác, 11 trụ đá bờ kênh, 16 cột hiên phố Đông, bảng thực đơn gỗ, 4 cây hồng/bồ đề, chum men, ghế gỗ, bảng phấn, tường lan can gác & tường ngói tiền cảnh sân hồng (chừa hành lang đi bộ rõ ràng).
- **Bậc đá xuống kênh không giật dịch chuyển:** căn đều `canal_step_0..4` (`y_top=-0.06..-0.46`, `WATER_Y=-0.55`) kèm gờ chắn mép nước `canal_step_edge`; chỉ kích hoạt `_rescue_from_water()` khi thực sự ngập sâu (`< water_y - 0.18`) hoặc rời mặt sàn (`not is_on_floor()` và `< water_y + 0.04`).
- **Đóng kín ranh giới & giữ vị trí `Tour → 1P/3P` thông minh:** bổ sung lan can đá có va chạm tại `south_plaza_rail`, `east_south_rail`, `north_plaza_rail_e/w`, `pond_east_rail`, nối tường `west_wall_s_ext` & bịt khoảng trống `west_backlot_wall_n`, bỏ `east_pond_walk` thừa; khi chuyển `Tour → 1P/3P`, người đứng trên `WalkDeck_*` hợp lệ (kể cả bến ao sen `(-2.8, -27.2)` và cầu vòm) sẽ ở nguyên tại chỗ thay vì bị đẩy về `Bến Đông`.
- **Ánh sáng đèn lồng & biển hiệu tự nhiên:** hạ `board_east_tea` xuống tầm mắt `1.35m` kèm bảng gỗ đứng; thay cầu `SphereMesh` đè lên đèn lồng Blender bằng lõi sáng additive mờ (`r=0.06`) ẩn khi tắt đèn; đồng bộ tọa độ đèn lồng cửa `甜颜蜜屿` & `Bến Ao Sen`.
- **Đồng bộ tên khu vực & an toàn đứng dậy/xuống thuyền:** bổ sung `_sync_zone_caption()` hiển thị đúng khu vực khi vào `1P/3P`, dịch chuyển nhanh hoặc rời thuyền; định tuyến `_stand_up()` / `_exit_boat()` qua kiểm tra mặt sàn & khôi phục `player_col.disabled = false`.

## Tính năng mới v3.0
- **Kiến trúc rỗng & 6 cánh cửa bản lề:** cổng `Cổng Sân Như Ý` (`Door_Courtyard_L/R`), tiệm `甜颜蜜屿` (`Door_SweetShop`) có hốc trà ấm áp, quán trà `茶决决` (`Door_Teahouse_L/R` — 4 tường rỗng, sàn gỗ, bàn ghế thấp, quầy trà, thông cửa trước & sau ra hồ), và `Cổng Bến Sen` (`Door_PondGate`) nối thẳng xuống bến gỗ `Boat Pier`.
- **Mặt sàn dốc & cầu vòm vật lý thực (`walk_decks`):** thay mặt phẳng lớn `y=0` bằng hệ thống `walk_decks` + `colliders` tách chính xác — **cầu vòm đá** có 13 tấm cong parabol + dốc chuyển tiếp, cầu bằng, bậc đá xuống kênh, sàn gỗ quán trà, lối đi ven hồ và bến thuyền; hỗ trợ cơ chế cứu hộ khi rơi xuống nước.
- **Nhân vật, ngồi cúi & tương tác TPS/FPS (`[E]`):** tạo hình lữ khách Huy Châu (`TravelerAvatar`: áo Hanfu chàm, dải đỏ, nón lá rộng vành, tay chân & đèn lồng đung đưa), ngồi cúi (`C`/`Ctrl`, hạ capsule `1.65 → 1.05m` có kiểm tra trần trước khi đứng dậy), FOV động khi chạy nhanh, tương tác đóng/mở cửa, ngồi ghế, bật/tắt đèn lồng, đọc bảng thông tin/thực đơn (`show_reader`), rung chuông gió ngũ cung (`Prop_WindChime`), và **chèo thuyền `乌篷船`** (`W/S` đẩy, `A/D` lái, tạo vệt nước động `boat_pos` trong ao sen).
- **Minimap trực tiếp & Dịch chuyển nhanh (`[V]`/`[J]`):** widget `MinimapWidget` hiển thị sông, đường đi, công trình, vị trí người chơi, hướng nhìn, thuyền và trạng thái cửa trực tiếp; mở bản đồ lớn để dịch chuyển nhanh (kèm chuyển cảnh fade mượt) tới 6 khu vực khô ráo (`Bến Đông`, `Sân Hồng 如意`, `Cửa 甜颜蜜屿`, `Cầu Vòm Đá`, `Quán Trà 茶决决`, `Bến Ao Sen`).
- **Âm thanh SFX tạo thủ tục (`SfxBank`):** tổng hợp WAV 16-bit mono 22050 Hz nhẹ (<350 KB RAM, không phụ thuộc file ngoài) cho bước chân theo chất liệu (`stone`/`wood`/`bridge`), tiếng cửa gỗ kẽo kẹt, chuông gió ngũ cung, bật đèn, tát nước/chèo thuyền, ngồi và dịch chuyển nhanh.
- **Tối ưu Layer Culling & Water Tiers:** tách layer `1` (kiến trúc chính phản chiếu phẳng), layer `2` (đất & mặt nước), layer `4` (`Town_Persimmons`, `Props_DetailStone` ẩn khỏi `refl_cam`), tách hậu cảnh `Env_Sky_*` tắt đổ bóng; phân cấp chất lượng nước `water_tier` (`0` Android, `1` desktop iGPU, `2` desktop dGPU) đồng bộ cùng mức đồ họa `Cao`/`Nhẹ`.

## Bộ nhận diện, Logo & Icon v3.0
- **Biểu tượng thiết kế riêng (`godot_project/assets/icons/`):** `logo_emblem.png` (gắn trong HUD từng OS), `splash_logo.png` (màn hình khởi động), `icon.png`.
- **Bộ 20 icon UI vector riêng (`godot_project/assets/icons/ui/`):** PNG `96×96` RGBA sắc nét (nén lossless `compress/mode=0`), tự đổi sắc độ theo chủ đề `Sakura` / `Tối` (17 icon v2.2 + 3 icon v3.0: `door.png`, `map.png`, `crouch.png`).
- **Windows:** `app_windows.ico` đa kích thước **7 khung 32-bit** (`16, 24, 32, 48, 64, 128, 256 px`), nhúng trực tiếp cùng version metadata (`3.1.0.0`) vào `CoTranHuyChau.exe`.
- **Linux:** bộ `hicolor` đầy đủ **5 cỡ** (`48, 64, 128, 256, 512 px`) dưới `assets_src/icons/linux/hicolor/`, đóng gói kèm `install.sh` / `uninstall.sh` / `run.sh`. Loại bỏ `assets/icons/app_windows.ico` khỏi PCK (`exclude_filter`) để gọn gói cài đặt.
- **Android:** `main_192.png` + adaptive icon 432×432 (`icon_android_fg.png`, `icon_android_bg.png`, và **`icon_android_monochrome.png`** cho Android 13+ themed icons), `versionCode=310` / `versionName="3.1.0"`. Loại bỏ `assets/icons/app_windows.ico` khỏi APK (`exclude_filter`) để tiết kiệm ~117 KB.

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

### Android — Material You Touch-First Mobile UI (v3.0)
- **Mặc định ngang (`userLandscape` / `sensorLandscape`):** `project.godot` đặt `window/handheld/orientation=4` (`SCREEN_SENSOR_LANDSCAPE`), được Godot 4.8 ánh xạ sang Android `screenOrientation=11` (`userLandscape` — mở ngang ngay cả khi khóa xoay hệ thống, cho phép lật 180° khi bật tự xoay; **CI chấp nhận `{6, 11}` (`sensorLandscape`/`userLandscape`) và chặn hồi quy về `fullUser`/`13`, `portrait`/`1`, `sensor`/`4`, `user`/`3` hoặc thiếu**).
- **Nút Xoay màn hình trong ứng dụng:** cho phép chuyển đổi nhanh giữa ngang và dọc ngay trên HUD mà không cần đổi cài đặt hệ thống.
- **Tỉ lệ DP vật lý thực (`412dp` short-side scaling):** kích thước chữ, nút bấm và khoảng cách tự quy đổi theo mật độ điểm ảnh thực (giữ vùng chạm tối thiểu `>= 44dp`, hiển thị chuẩn trên cả màn hình dọc `412dp` lẫn ngang `412dp`).
- **Bố cục thích ứng ngang/dọc:** ưu tiên mở rộng vùng nhìn 3D (không có thanh full-width): pill thương hiệu/cảnh góc trái trên (`44dp`) kèm **Minimap tương tác** (`88×88dp` ngang / `72×72dp` dọc — chạm để mở bản đồ dịch chuyển nhanh), cụm nút tròn **20 icon vector UI** góc phải trên (`44×44dp` ngang / `42×42dp` dọc: Ngày/Đêm, Xoay màn hình, Cài đặt, Ẩn HUD), **`TouchJoystick`** `132×132dp` góc trái dưới (`1P`/`3P`), cụm nút tròn công thái học góc phải dưới (Nhảy, Chạy nhanh, **Ngồi cúi**, **Tương tác ngữ cảnh** phát sáng khi vào tầm, đổi chế độ), và thanh capsule căn giữa đáy ở chế độ `Tour` (`1P | 3P | Tour` + `Góc & Đèn`). Khi xoay **ngang**, bảng điều khiển & bản đồ mở dạng **modal 2 cột** gọn thấp; khi xoay **dọc**, bảng mở dạng **slide-up Bottom Sheet** 1 cột ôm khít nội dung.
- **Tiện ích mobile:** tự căn **Safe Area** (tai thỏ/cử chỉ, kể cả lỗ đục camera cạnh trái khi cầm ngang), giữ sáng màn hình, **nút Back thông minh** (đóng modal/Bottom Sheet → mở HUD → thoát `1P`/`3P` về `Tour` → thoát ứng dụng), **phản hồi rung (haptics `Input.vibrate_handheld(16)`, bật/tắt trong bảng điều khiển)**, vuốt 1 ngón xoay góc nhìn, **pinch 2 ngón phóng to/thu nhỏ**.
- **Tối ưu nhiệt & pin TBDR:** `refl_scale=0.30`, `refl_cap=360`, `refl_interval=5`, `shadow_size=1024`, `render_scale=0.85`, `water_tier=0`, MSAA tắt, đom đóm `28`, cánh hoa `16`, cap `60 FPS`, VSync bật; texture cảnh nén ETC2/ASTC (`import_etc2_astc=true`, `compress/mode=2`, `mipmaps/generate=true`), riêng icon trong `assets/icons/` (kể cả 20 icon `assets/icons/ui/`) giữ lossless (`compress/mode=0`).

## Phím tắt (Desktop: Windows & Linux)
| Phím | Chức năng |
| :--- | :--- |
| `WASD` / mũi tên | Di chuyển (hoặc đẩy/lái thuyền khi đang ở trên thuyền) |
| `Shift` | Chạy nhanh (tăng FOV động) |
| `C` / `Ctrl` | Ngồi cúi / đứng dậy |
| `E` | Tương tác (mở/đóng cửa, ngồi ghế, bật/tắt đèn, đọc bảng, rung chuông gió, lên/rời thuyền) |
| `V` / `J` | Mở / đóng Bản đồ lớn & Dịch chuyển nhanh |
| `Space` | Nhảy (hoặc đứng dậy khi đang ngồi) |
| `Click` / `Esc` | Khóa chuột FPS (`1P`/`3P`); `Esc` theo thứ tự: thả chuột → đóng panel/bản đồ/reader → mở lại HUD |
| `1` – `6` | Chuyển nhanh 6 góc quay giống video |
| `Tab` | Đổi chế độ `1P` / `3P` / `Tour` |
| `F2` | Mở / đóng Inspector (Windows), Popover (Linux) hoặc Bottom Sheet (Android) |
| `N` | Chuyển mượt Hoàng hôn ↔ Đêm |
| `G` | Đổi mức đồ họa `Cao` ↔ `Nhẹ` |
| `M` | Bật / tắt âm thanh môi trường & SFX |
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
1. Chạy `--import` và `--check-only` cho **cả 9 script GDScript** (`os_profile.gd`, `theme_tokens.gd`, `sfx_bank.gd`, `minimap_widget.gd`, `touch_joystick.gd`, `hud_windows.gd`, `hud_linux.gd`, `hud_android.gd`, `main.gd`).
2. **Windows:** cài Wine (`WINEDLLOVERRIDES=mscoree,mshtml=`), tải `rcedit-x64.exe` `v2.0.0` và **xác thực SHA256** (`3e7801db1a5edbec91b49a24a094aad776cb4515488ea5a4ca2289c400eade2a`) trước mỗi lần chạy để nhúng `app_windows.ico` + metadata phiên bản `3.1.0.0` vào `CoTranHuyChau.exe` (yêu cầu `binary_format/embed_pck=false` trong `export_presets.cfg`; CI từ chối chạy `rcedit` nếu phát hiện PCK nhúng đuôi `GDPC`), sau đó chạy bản vá & tự kiểm chứng PE `RT_GROUP_ICON` (trỏ `GODOT_ICON` về id `0` 7 khung đúng `dwBytesInRes`/`wPlanes=1`/`wBitCount=32`), kiểm tra header `MZ`/`GDPC`, kèm `CoTranHuyChau.pck`, `icon.png`, `README.md`.
3. **Linux:** đóng gói `CoTranHuyChau.x86_64` (đã loại `assets/icons/app_windows.ico` qua `exclude_filter`), `hicolor/` (5 cỡ `48–512`), `run.sh`, `install.sh`, `uninstall.sh`, `CoTranHuyChau.desktop`, `icon.png`, `README.md`.
4. **Android:** xuất `CoTranHuyChau-android.apk` (`arm64-v8a` + `armeabi-v7a`, `versionCode=310`, `versionName="3.1.0"`, đã loại `assets/icons/app_windows.ico` qua `exclude_filter`), xác minh chữ ký bằng `apksigner verify --print-certs`, và **kiểm tra `aapt2 dump badging` + `aapt2 dump xmltree AndroidManifest.xml`** bắt buộc `versionCode='310'`, `versionName='3.1.0'` và `screenOrientation` thuộc `{6, 11}` (`sensorLandscape` / `userLandscape` — Godot 4.8 xuất `userLandscape=11`, từ chối `fullUser`/`13`, `portrait`/`1`, `sensor`/`4`, `user`/`3` hoặc thiếu).
5. Upload Artifacts (30 ngày) và tự tạo **GitHub Release** khi push tag `v*` (ví dụ `git tag v3.1.0 && git push origin v3.1.0`) kèm đủ 3 secret `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`.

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
- Bộ logo/icon v3.0 (bao gồm 20 icon UI vector `assets/icons/ui/`), biển hiệu chữ Hán (`Noto Sans CJK SC`), hoa lá/sen/liễu/dù/đèn cá chép, 3D scene (`town_map.blend`), âm thanh môi trường (`ambient_huizhou.ogg`) và SFX tạo thủ tục (`sfx_bank.gd`): tạo nội bộ bằng Python/PIL/numpy/Blender 5.3.1.
