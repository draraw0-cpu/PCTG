# Cổ trấn Huy Châu v4.1 — Bản đồ 3D (Blender 5.3.1 + Godot 4.8)

Bản đồ 3D tương tác cổ trấn phong cách Huy Châu (Vụ Nữ Châu / Giang Nam), hỗ trợ **Hoàng hôn rực lửa ↔ Đêm giờ xanh** chuyển mượt theo thời gian thực qua **`TouchSlider` đa chạm**, gương nước phản chiếu Fresnel (`Planar Reflection`), **lan can/đá chạm khắc PBR có AO nướng sẵn, không gian mở thoáng rộng không tường vô hình, lầu gỗ 2F có cầu thang đi lên mượt, hành lang sau quán trà thông thẳng ra bến thuyền, vật lý nội suy & chống xuyên (`anti-tunneling`), cửa `AnimatableBody3D` mở êm không hất văng, camera 3P swept-sphere, minimap & dịch chuyển nhanh 7 khu vực, thuyền chèo mượt trên ao sen & âm thanh SFX tạo thủ tục**, cùng **giao diện & bộ nhận diện riêng cho từng hệ điều hành** (**Windows**, **Linux**, **Android**) trên Godot 4.8 (`GL Compatibility / GLES3`).

## Nâng cấp v4.1 (TouchSlider, Smooth Physics, Textured Stone PBR & Poly/Draw Optimization)
- **Thanh ánh sáng `TouchSlider` đa chạm thực (`touch_slider.gd`):** sửa tận gốc lỗi không kéo được thanh thời gian trên Android khi `pointing/emulate_mouse_from_touch=false` (vốn khiến `HSlider` bỏ qua `InputEventScreenTouch`/`InputEventScreenDrag`). `TouchSlider` xử lý song song cảm ứng thô (kèm `_input()` kéo/nhả ngoài khung) và chuột, tiêu thụ sự kiện tránh lọt sang camera/`ScrollContainer`, thay thế toàn bộ `HSlider` trên cả 3 HUD (`sheet_time_sl` `44dp` Android, `insp_*_sl` Windows, `pop_*_sl` Linux); kết hợp đường dẫn nhẹ `hud_set_night_drag(v)` (không rebuild `_sync_hud()` khi kéo, giãn nhịp `refl_vp` `>=90ms`) và `hud_set_night_commit(v)` khi nhả.
- **Vật lý mượt 90/120 Hz & sửa lỗi vướng/giật (`project.godot` + `main.gd` + `build_huizhou_town.py`):**
  - Bật `physics/common/physics_interpolation=true` (tắt nội suy trên `refl_cam`, gọi `_reset_actor_interpolation()` khi spawn/dịch chuyển/Tour→1P/lên-xuống thuyền-ghế).
  - **Sửa lỗi kẹt bậc trên cùng cầu thang `court_stairs_ramp`:** căn phẳng mặt đỉnh cầu thang với `court_balcony_landing` (`y=3.050m`, xóa gờ nhô `+0.018m`), nâng `floor_max_angle` `46°→52°`, `wall_min_slide_angle` `8°→6°`, `MAX_STEP_DISP=0.10`, bỏ qua pháp tuyến dốc đi bộ (`n.y > 0.62`).
  - **Khử giật ngược khi trượt tường chéo 45° & mép bến:** chiếu `step_in_h` (trước `move_and_slide()`) 2 lượt qua toàn bộ pháp tuyến tường; căn phẳng mặt ngoài `Door_Courtyard_L/R` (pivot `-4.485`) và `sweet_jamb_n/s` tại `x=-4.375`; căn ngoài `pier_post_w/e` phẳng mặt trong `pier_rail_w/e` (`-4.050/-1.550`); nối khít `canal_step_4` với `canal_step_edge`.
  - **Mở thông hành lang sau quán trà `茶决决` ra bến thuyền:** nới rộng `pond_boardwalk` về phía bắc tới `z=-27.00` (từ `-26.20`), nâng lối đi giữa `teahouse_back` và lan can từ `0.62m` lên **`1.42m` thông thoáng** nối liền ra `boat_pier` (`z∈[-29.00, -27.00]`).
  - Làm mượt `bridge_arch_0..12` (`max overlap lip 0.0015m`, từ `0.0555m`) và gộp các đoạn lan can `pond_south_rail_*` thẳng hàng.
- **Đá chạm khắc PBR có AO nướng sẵn & tối ưu poly/bóng/phản chiếu:**
  - Giảm **`23.4%` tam giác GLB** (`79,258 → 60,646` tris / `59,678` Blender tris, `huizhou_town.glb` **`7129 KB`**) trên `Town_StoneCarved` (`12,548→9,170`), `Props_DetailStone` (`7,248→3,544`), `Town_Bark` (`9,548→5,370`), `Town_WoodDark` (`7,312→5,188`), `Town_Roof` (`9,292→7,692`), `Town_Persimmons` (`5,164→3,464`), `Town_LanternAmber` (`2,732→1,392`).
  - Gắn PBR đá vôi phong hóa (`stone_moss_albedo/nor/arm.jpg`, `uv_scale=0.45`, `albedo_tint=(1.42,1.38,1.32)`, AO nướng vào `COLOR_0`) cho `Town_StoneCarved` & `Props_DetailStone` thay bề mặt trắng phẳng.
  - Lọc bóng đổ (`cast_shadow=OFF` cho vật trang trí/phát sáng/cỏ hoa/hậu cảnh), chuyển chi tiết nhỏ sang `layers=4` (ẩn khỏi `refl_cam`), tạm dừng cập nhật `refl_vp` khi ở Sân Hồng hoặc Lầu 2F (`distance_squared>0.04` / `dot<0.996`), tinh chỉnh bóng sắc nét (`max_distance=40.0`, `bias=0.025`, `normal_bias=2.0`, `blur=1.4`) và `WorldEnvironment` (`contrast=1.06`, `saturation=1.08`, `glow_hdr_threshold=1.32`).
- **Số liệu cảnh 3D v4.1 (`huizhou_town.glb` `7177 KB`):** `60,296` Blender tris, `36` `walk_decks`, `150` `colliders` (`>=0.30m`), `27` `solid_props`, `6` cửa `AnimatableBody3D` (`col_thick=0.22m`, `overlaps=[]`), `13` `interactables`, `7` `zones`, `21` đèn lồng, `7` `warm_lights` (`<=7`).

## Bản sửa lỗi hiệu năng, khe hở 3D & vật lý (v4.1 polish)
- **Khử giật/khựng khi di chuyển (`hud_{linux,windows,android}.gd`, `theme_tokens.gd`, `minimap_widget.gd`, `main.gd`):**
  - Thay ký tự thiếu glyph gây quét `fontconfig` mỗi lần `_sync_hud()` (`btn_auto` `'▶'` `115.2 ms`, `btn_menu` `'≡'` `103.9 ms`) bằng icon PNG (`play.png`/`pause.png`/`settings.png`), bỏ mũi tên `'→'` ở `hud_windows.gd`, và đổi màu chữ CJK `zone_btns` sang `self_modulate` (khử spike `33.9 ms`).
  - Dirty-cache `ThemeTokens.style_btn()` và text/icon trên cả 3 HUD; `sync_state()` steady giảm **`238.4–359.7 ms → 3.56–5.44 ms`**, `full_sync_hud()` **`250.0–455.3 ms → 4.15–16.24 ms`**.
  - Kích hoạt thực `profile.refl_interval` (`_refl_skip_counter`) trong `_sync_reflection_camera()`, bỏ gọi lặp `_apply_safe_area()` trong `_sync_hud()`, cache texture/query/buffer, tiết chế cập nhật stats `4 Hz`, tăng `MAX_STEP_DISP=0.12`.
  - Đo trực tiếp trên **Mesa Intel(R) HD Graphics 5500 (`X11`)**: `0` khung hình `>40 ms` trên cả 6 chặng (trước: `13` spike, `p99` giảm từ `268–331 ms → 16.9–30.0 ms`, `low_quality avg 18.7 → 8.5 ms`).
- **Đóng kín khe hở & căn khớp vật lý (`scripts/build_huizhou_town.py`):**
  - Bậc kênh & cầu: mở rộng `canal_step_0/4` sát gờ đá, căn `canal_step_edge` đúng 1:1 (bỏ phần nhô ảo `-0.23m`); thêm tấm đáy tối & dốc đá thực cho `bridge_flat`; khép khe lan can & kéo dài thành đá dốc `bridge_arch_ramp_w/e`.
  - Sân hồng & lầu 2F: hạ gạch bước chân phẳng mặt sân, thêm thanh treo `Banner_RuYi`, khung giá chữ A chạm đất cho `court_chalkboard`, đế đá tròn dưới `court_urn` (`0` đảo gốm lơ lửng), dây treo festoon + dây rọi dọc cho 3 đèn lồng cá chép, mở rộng cột hiên nam + collider `court_eave_post_0..2`, chỉnh chiều cao collider ghế/chậu, thêm trụ cửa `court_portal_jamb_n/s`, nối chân lan can cầu thang xuống đất + bịt gầm `court_stairs_under_s` + sửa lỗi bản rộng `balcony_landing_rail_s_w`.
  - Quán trà & bến ao sen: thêm ván gỗ, thanh treo & 2 ty sắt cho `Sign_ChaJueJue_V`, thêm collider `teahouse_stool_0..3`, nới cánh `Door_PondGate` khép khít `1.80m` + tường hồi `pond_gate_return_w`, khép khe ván & thêm ván đáy cho `pond_boardwalk`/`boat_pier`, dời cột góc lan can áp sát trụ sen đá.

## Lịch sử nâng cấp v4.0 (True Walkable Town & Anti-Tunneling Physics)
- **Vật lý chống xuyên (`Anti-Tunneling`) & trượt tường mượt (`project.godot` + `main.gd`):** thiết lập `[physics]` (`physics_ticks_per_second=60`, `max_physics_steps_per_frame=4`); nâng `PLAYER_RADIUS=0.42`, `STAND_HEIGHT=1.68`, `CROUCH_HEIGHT=1.06`, `safe_margin=0.008`, `wall_min_slide_angle=8°`, `floor_snap_length=0.40`, `floor_max_angle=46°`, `max_slides=6`; kẹp `dt <= 0.033s` và chia **1–3 bước phụ (`MAX_STEP_DISP=0.14m`)** kèm chiếu tiếp tuyến & kẹp vận tốc ngang sau `move_and_slide()` — triệt tiêu hoàn toàn hiện tượng đâm xuyên tường/cửa khi chạy nhanh hoặc giật ngược vận tốc.
- **Cửa bản lề `AnimatableBody3D` không hất người chơi:** 6 cánh cửa dùng `AnimatableBody3D` với collider dày `col_thick=0.22m`; trong lúc xoay `0.38s`, cửa tạm chuyển sang `collision_layer=8` (không đẩy capsule) và chỉ khôi phục `1 | 8` khi người chơi đã rời khỏi khung cửa (`pending_solid`); mở quay ra xa người chơi (riêng `SweetShop` và `PondGate` giữ góc an toàn theo tường).
- **Camera 3P Swept-Sphere & 1P chống cắt tường:** tích hợp `SpringArm3D` (`SphereShape3D r=0.24`, `margin=0.06`) kết hợp `space.cast_motion()` đồng bộ ngay trong frame; chế độ `1P` đặt `camera.near=0.05`, giảm lắc đầu (`0.028m`), và thu gọn vành nón lá `TravelerAvatar` (`<= 0.40m`) nằm trọn trong capsule `0.42m`; va chạm thuyền với bờ/bến được đệm đàn hồi trượt tiếp tuyến mượt thay vì giật tọa độ.
- **Không còn tường vô hình — `137` colliders dày `>= 0.30m`:** thay cọc đá rời & tường vô hình `1.4m` bằng **lan can đá chạm khắc Giang Nam liên tục** (`height=0.72m`, `thick=0.34m`) tại `x=±1.96` và hai đầu kênh, chừa lối mở sạch tại `bridge_flat` (`2.40m`), `bridge_arch` (`2.20m`) và bậc đá `canal_step_0..4` (kèm gờ đá thực `canal_step_edge`); toàn bộ lan can ao sen, bến gỗ và quảng trường đều khớp tuyệt đối giữa hình ảnh và va chạm (`0` collider `<0.30m`).
- **Tái thiết kế không gian rộng rãi & loại bỏ cửa giả:**
  - **Phố Đông & hiên trà:** đẩy mặt tường `east_shops` ra **`x=9.40`** (cột hiên `x=7.40`, hành lang có mái **`1.85m`**); dời ghế đá về `x=6.00, z=14.75` mở đại lộ ven kênh **`3.55m`**; trồng `east_tree_prom` gọn trong bồn cây `east_planter`, hạ `board_east_tea` xuống tầm mắt (`x=7.15, y=1.35`).
  - **Xóa bỏ 2 cửa giả bị khóa kín:** thay bằng cửa sổ vòm hoa văn phát sáng kiểu Huy Châu — **mọi khung cửa trong thị trấn đều mở đi vào được**.
  - **Tiệm `甜颜蜜屿` rộng rãi:** mở rộng cửa (`z∈[2.85,4.65], h=2.65m`) & gian trong `2.4m × 2.8m`, cắt gọn `court_north` tới `x=-6.90`, `Door_SweetShop` xoay gọn `-98°` áp sát tường.
  - **Sân Hồng `如意` mở thoáng + Lầu gỗ 2F đi lên thực (`7. Lầu Sân Hồng`):** gỡ tường ngói chắn giữa sân (`z=14.7`) dời sát tường nam (`z=17.30`), trồng `court_tree_2` gọn trong bồn cây; dựng **cầu thang gỗ dốc thực (`court_stairs_ramp`, `rx=+0.65145 rad`)** dẫn lên **sàn lầu 2F (`y_top=3.05m`, lan can gỗ `0.95m`)** và bổ sung khu vực dịch chuyển nhanh thứ 7 (`courtyard_balcony`, `pos=[-15.0, 3.12, 7.6]`).
  - **Quán trà `茶决决` rộng thoáng:** đẩy `teahouse_counter` sát `x=3.48` và bàn trà sang `x=-1.55`, mở lối đi trung tâm **`4.29m`** nối thẳng từ cửa trước ra cửa sau bến ao sen.
- **Số liệu cảnh 3D v4.0 (`huizhou_town.glb` `7917 KB`):** `78,074` tris, `49` batches, `63` objects, `36` `walk_decks`, `137` `colliders`, `27` `solid_props`, `6` cửa `AnimatableBody3D`, `13` `interactables`, `7` `zones`, `21` đèn lồng, `7` `warm_lights` (`<=7`).

## Lịch sử bản sửa lỗi & nâng cấp v3.1
- **Hốc trà `甜颜蜜屿` mở thông thực sự:** cắt gọn tường & collider `court_north`, bổ sung sàn gỗ `WalkDeck_wood`, quầy trà gỗ kèm bình trà gốm & khung cửa đá; cắt gọn `west_wall_mid2` khớp cổng bến sen.
- **Chống đi xuyên vật thể (`134` colliders / `26` `solid_props`):** bổ sung va chạm cho bồn cây, ghế đá, thùng rác, cột hiên, bảng thực đơn, cây hồng/bồ đề, chum men, ghế gỗ, bảng phấn.
- **Bậc đá xuống kênh không giật dịch chuyển:** căn đều `canal_step_0..4` (`y_top=-0.06..-0.46`, `WATER_Y=-0.55`); chỉ `_rescue_from_water()` khi thực sự ngập sâu (`< water_y - 0.18`) hoặc rời mặt sàn (`not is_on_floor()` và `< water_y + 0.04`).
- **Đóng kín ranh giới & giữ vị trí `Tour → 1P/3P` thông minh:** bổ sung lan can đá có va chạm quanh chu vi; giữ người chơi đứng trên `WalkDeck_*` hợp lệ (bao gồm bến ao sen, cầu vòm và từ v4.0 cả lầu 2F).
- **Ánh sáng đèn lồng & đồng bộ HUD:** thay cầu đè đèn lồng bằng lõi sáng additive mờ (`r=0.06`, ẩn khi tắt đèn), bổ sung `_sync_zone_caption()`, định tuyến `_stand_up()`/`_exit_boat()` qua `_resolve_safe_walk_pos()`.

## Tính năng cốt lõi (từ v3.0)
- **Kiến trúc rỗng & 6 cánh cửa bản lề:** cổng `Cổng Sân Như Ý` (`Door_Courtyard_L/R`), tiệm `甜颜蜜屿` (`Door_SweetShop`), quán trà `茶决决` (`Door_Teahouse_L/R`, thông cửa trước & sau ra hồ), và `Cổng Bến Sen` (`Door_PondGate`).
- **Mặt sàn dốc & cầu vòm vật lý thực (`walk_decks`):** hệ thống `walk_decks` + `colliders` tách chính xác — cầu vòm đá 13 tấm cong parabol + dốc chuyển tiếp, cầu bằng, bậc đá xuống kênh, cầu thang & sàn gỗ lầu 2F, sàn gỗ quán trà, lối đi ven hồ và bến thuyền.
- **Nhân vật, ngồi cúi & tương tác TPS/FPS (`[E]`):** lữ khách Huy Châu (`TravelerAvatar`: Hanfu chàm, dải đỏ, nón lá rộng vành `<=0.40m`), ngồi cúi (`C`/`Ctrl`, hạ capsule `1.68 → 1.06m` có kiểm tra trần), FOV động khi chạy nhanh, tương tác đóng/mở cửa, ngồi ghế, bật/tắt đèn lồng, đọc bảng thông tin/thực đơn (`show_reader`), rung chuông gió ngũ cung (`Prop_WindChime`), và **chèo thuyền `乌篷船`**.
- **Minimap trực tiếp & Dịch chuyển nhanh (`[V]`/`[J]`):** `MinimapWidget` hiển thị sông, đường đi, công trình, vị trí người chơi, hướng nhìn, thuyền và trạng thái cửa trực tiếp; mở bản đồ lớn dịch chuyển nhanh (fade mượt) tới **7 khu vực khô ráo** (`Bến Đông`, `Sân Hồng 如意`, `Cửa 甜颜蜜屿`, `Cầu Vòm Đá`, `Quán Trà 茶决决`, `Bến Ao Sen`, `Lầu Sân Hồng`).
- **Âm thanh SFX tạo thủ tục (`SfxBank`):** tổng hợp WAV 16-bit mono 22050 Hz nhẹ (<350 KB RAM) cho bước chân theo chất liệu (`stone`/`wood`/`bridge`), cửa gỗ kẽo kẹt, chuông gió ngũ cung, bật đèn, tát nước/chèo thuyền, ngồi và dịch chuyển nhanh.
- **Tối ưu Layer Culling & Water Tiers:** layer `1` (kiến trúc chính phản chiếu phẳng), layer `2` (đất & mặt nước), layer `4` (`Town_Persimmons`, `Props_DetailStone` ẩn khỏi `refl_cam`), tách hậu cảnh `Env_Sky_*` tắt đổ bóng; phân cấp chất lượng nước `water_tier` (`0` Android, `1` desktop iGPU, `2` desktop dGPU).

## Bộ nhận diện, Logo & Icon
- **Biểu tượng thiết kế riêng (`godot_project/assets/icons/`):** `logo_emblem.png` (gắn trong HUD từng OS), `splash_logo.png` (màn hình khởi động), `icon.png`.
- **Bộ 20 icon UI vector riêng (`godot_project/assets/icons/ui/`):** PNG `96×96` RGBA sắc nét (nén lossless `compress/mode=0`), tự đổi sắc độ theo chủ đề `Sakura` / `Tối` (bao gồm `door.png`, `map.png`, `crouch.png`).
- **Windows:** `app_windows.ico` đa kích thước **7 khung 32-bit** (`16, 24, 32, 48, 64, 128, 256 px`), nhúng trực tiếp cùng version metadata (`4.1.0.0`) vào `CoTranHuyChau.exe`.
- **Linux:** bộ `hicolor` đầy đủ **5 cỡ** (`48, 64, 128, 256, 512 px`) dưới `assets_src/icons/linux/hicolor/`, đóng gói kèm `install.sh` / `uninstall.sh` / `run.sh`. Loại bỏ `assets/icons/app_windows.ico` khỏi PCK (`exclude_filter`) để gọn gói cài đặt.
- **Android:** `main_192.png` + adaptive icon 432×432 (`icon_android_fg.png`, `icon_android_bg.png`, và **`icon_android_monochrome.png`** cho Android 13+ themed icons), `versionCode=410` / `versionName="4.1.0"`. Loại bỏ `assets/icons/app_windows.ico` khỏi APK (`exclude_filter`) để tiết kiệm ~117 KB.

## Giao diện & tối ưu thực tế theo từng hệ điều hành

### Windows — Fluent / Mica Desktop UI
- **Bố cục:** Brand chip góc trái trên (logo + badge `WIN`), cụm tiện ích góc phải trên (FPS, `F11`, Ẩn HUD), **Bottom Dock** nổi căn giữa (đổi chế độ `1P` / `3P` / `Tour`, Hoàng hôn/Đêm, Auto Tour, nút `Cài đặt [F2]`), và **right Inspector Flyout** (`F2`) gồm 6 thẻ preset phím số, thanh thời gian, Render Scale, giới hạn FPS, VSync, MSAA/Chất lượng, âm lượng và độ nhạy chuột.
- **Tối ưu GPU thực tế (`OsProfile`):** tự phát hiện GPU tích hợp (Intel/UHD/llvmpipe) hay GPU rời — `refl_scale` `0.42`/`0.50`, `refl_cap` `512`/`640`, `refl_interval` `3`/`2`, `shadow_size` `2048`, `render_scale` `0.90`/`1.0`, MSAA tắt/`2X`, đom đóm `48`/`64`, cánh hoa `24`/`34`.
- **Tải về trực tiếp (không bọc `.zip`):** tải cả `CoTranHuyChau.exe` (đã nhúng `.ico` 7 khung + metadata phiên bản `4.1.0.0` qua `rcedit-x64.exe` v2.0.0) và `CoTranHuyChau.pck` đặt **cùng một thư mục**, rồi mở trực tiếp `CoTranHuyChau.exe` (giữ `binary_format/embed_pck=false` để tránh `rcedit` làm hỏng đuôi `GDPC`).

### Linux — GNOME 46 / Libadwaita Desktop UI
- **Bố cục:** **HeaderBar dạng viên thuốc** nổi trên giữa (logo, nhãn `Wayland`/`X11`, bộ chọn `1P | 3P | Tour`, nút mở menu), **thanh dọc scene rail bên trái** (`01–06` + Auto Tour), **Popover menu** góc phải trên (`F2` — thông tin GPU/display server, Chất lượng, Render Scale, Ánh sáng, Âm thanh, FPS cap, Theme), và thanh trạng thái phím tắt mảnh ở đáy.
- **Tối ưu GPU & Display Server:** tự nhận diện `Wayland`/`X11` và iGPU Intel/Mesa — `refl_scale` `0.36`/`0.44`, `refl_cap` `448`/`576`, `refl_interval` `4`/`2`, `shadow_size` `1024`/`2048`, `render_scale` `0.85`/`1.0`, MSAA tắt/`2X`, đom đóm `40`/`58`, cánh hoa `20`/`30`, cap `60 FPS`, VSync bật.
- **Chạy ngay với bản AppImage (độc lập 1 file, không bọc `.zip`):**
  ```bash
  chmod +x CoTranHuyChau-x86_64.AppImage
  ./CoTranHuyChau-x86_64.AppImage
  ```
- **Cài đặt & gỡ sạch từ gói `.tar.gz` (tùy chọn, không bọc `.zip`):**
  ```bash
  tar -xzf CoTranHuyChau-linux-x86_64.tar.gz -C ~/Games/CoTranHuyChau
  cd ~/Games/CoTranHuyChau
  ./run.sh        # Chạy trực tiếp (hoặc ./CoTranHuyChau.x86_64)
  ./install.sh    # Cài icon hicolor (48–512) & ~/.local/share/applications/cotranhuychau.desktop
  ./uninstall.sh  # Gỡ đúng các file icon và .desktop đã cài (giữ nguyên thư mục game)
  ```
  Gói vẫn kèm `CoTranHuyChau.desktop` và `icon.png` cho người dùng muốn tích hợp thủ công.

### Android — Material You Touch-First Mobile UI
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
Workflow [.github/workflows/build.yml](.github/workflows/build.yml) chạy trên các action Node.js 24 và giữ nguyên toàn bộ chốt bảo mật (`permissions: contents: read` ở cấp workflow, `contents: write` chỉ ở job `release`, ghim toàn bộ 10 bước action / 6 action khác nhau bằng commit SHA 40 ký tự, `persist-credentials: false`, `umask 077`, kiểm tra SHA512 Godot `4.8-stable` + templates, SHA256 `rcedit` & `appimagetool` `1.9.1`, từ chối secret thiếu 1–2/3 hoặc release debug trên tag `v*`, `apksigner verify --print-certs`, dọn keystore, `appimagetool` & Wine tạm với `if: always()`):
1. Chạy `--import` và `--check-only` cho **cả 10 script GDScript** (`os_profile.gd`, `theme_tokens.gd`, `sfx_bank.gd`, `minimap_widget.gd`, `touch_joystick.gd`, `touch_slider.gd`, `hud_windows.gd`, `hud_linux.gd`, `hud_android.gd`, `main.gd`).
2. **Windows:** cài Wine (`WINEDLLOVERRIDES=mscoree,mshtml=`), tải `rcedit-x64.exe` `v2.0.0` và **xác thực SHA256** (`3e7801db1a5edbec91b49a24a094aad776cb4515488ea5a4ca2289c400eade2a`) trước mỗi lần chạy để nhúng `app_windows.ico` + metadata phiên bản `4.1.0.0` vào `CoTranHuyChau.exe` (yêu cầu `binary_format/embed_pck=false` trong `export_presets.cfg`; CI từ chối chạy `rcedit` nếu phát hiện PCK nhúng đuôi `GDPC`), sau đó chạy bản vá & tự kiểm chứng PE `RT_GROUP_ICON` (trỏ `GODOT_ICON` về id `0` 7 khung đúng `dwBytesInRes`/`wPlanes=1`/`wBitCount=32`), kiểm tra header `MZ`/`GDPC`, xuất trực tiếp `CoTranHuyChau.exe` và `CoTranHuyChau.pck` (không nén `.zip`).
3. **Linux:** đóng gói `CoTranHuyChau.x86_64` (đã loại `assets/icons/app_windows.ico` qua `exclude_filter`, `embed_pck=true`), dựng bản độc lập **`CoTranHuyChau-x86_64.AppImage`** bằng `appimagetool` `1.9.1` xác thực SHA256 (`ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0`), kiểm tra `desktop-file-validate`, magic `ELF` + `AI\x02`, và đối chiếu SHA256/`GDPC` sau `--appimage-extract`; đồng thời xuất `CoTranHuyChau-linux-x86_64.tar.gz` (`hicolor/` 5 cỡ `48–512`, `run.sh`, `install.sh`, `uninstall.sh`, `CoTranHuyChau.desktop`, `icon.png`, `README.md`).
4. **Android:** xuất `CoTranHuyChau-android.apk` (`arm64-v8a` + `armeabi-v7a`, `versionCode=410`, `versionName="4.1.0"`, đã loại `assets/icons/app_windows.ico` qua `exclude_filter`), xác minh chữ ký bằng `apksigner verify --print-certs`, và **kiểm tra `aapt2 dump badging` + `aapt2 dump xmltree AndroidManifest.xml`** bắt buộc `versionCode='410'`, `versionName='4.1.0'` và `screenOrientation` thuộc `{6, 11}` (`sensorLandscape` / `userLandscape` — Godot 4.8 xuất `userLandscape=11`, từ chối `fullUser`/`13`, `portrait`/`1`, `sensor`/`4`, `user`/`3` hoặc thiếu).
5. Upload trực tiếp từng file (`archive: false`, `if-no-files-found: error`, 30 ngày, **không bọc `.zip`**) gồm `CoTranHuyChau.exe`, `CoTranHuyChau.pck`, `CoTranHuyChau-x86_64.AppImage`, `CoTranHuyChau-linux-x86_64.tar.gz`, `CoTranHuyChau-android.apk`, và tự tạo **GitHub Release** khi push tag `v*` (tải với `skip-decompress: true`).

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
- Bộ logo/icon (bao gồm 20 icon UI vector `assets/icons/ui/`), biển hiệu chữ Hán (`Noto Sans CJK SC`), hoa lá/sen/liễu/dù/đèn cá chép, 3D scene (`town_map.blend`), âm thanh môi trường (`ambient_huizhou.ogg`) và SFX tạo thủ tục (`sfx_bank.gd`): tạo nội bộ bằng Python/PIL/numpy/Blender 5.3.1.
