# Checklist benchmark LARPDEV (bạn chạy khi rảnh)

Mục tiêu: tạo save **BENCH-CITY** ở Ocean Beach, rồi chạy baseline và từng
patch. Chỉ cần làm phần setup **một lần**. Các phase sau có thể chạy riêng,
nghỉ giữa chừng rồi chạy tiếp.

> Không chỉnh `settings.ini`, `menyooConfig.ini` hay `startup_preset.ini`.
> Đóng browser, launcher, tool quay màn hình trước mỗi lần chạy.

Mở PowerShell và vào thư mục làm việc:

```powershell
cd "D:\download\GTA 6\LarpDev"
```

## 0. Kiểm tra trước khi bật game

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bench\check-prereqs.ps1
```

Tất cả dòng phải là `OK`. Nếu có `FAIL`, gửi nguyên output cho mình; đừng chạy
tiếp. Script này kiểm tra cả hash và commit nhúng trong 8 file patch.

## 1. Tạo save BENCH-CITY (một lần)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bench\launch-city-setup.ps1
```

Script bật game với **FG off, cap 60** cho nhẹ, và chờ bạn tự thoát.

Trong game:

1. Load save hiện tại, đợi vào world (khoảng 70 giây với cache ấm).
2. Mở Menyoo: **F7**, hoặc **RB + D-Pad Down**.
3. Vào **Main Menu → Scripts & Macros** (tiếng Việt: **Thực đơn chính →
   Tập lệnh và Macro**), chọn **city-setup**.
4. Xác nhận đang ở **Ocean Beach**, trời trưa, quang, khóa thời tiết.
5. Chụp 1 ảnh màn hình ở đây.
6. Mở pause menu, lưu vào slot mới tên **BENCH-CITY**. Nếu bản build không có
   lưu tay, báo lại ngay.
7. Thoát game bình thường để save ghi xuống đĩa.

Nếu Ocean Beach bị kẹt trong nhà hoặc góc tối, chạy **city-downtown** thay thế
rồi chụp lại.

## 2. Pilot (khoảng 8 phút)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-suite.ps1 `
  -Session pilot -Builds rc4,dev -Modes raw -Runs 1
```

Mục đích: xác nhận save load thẳng vào thành phố, route chạy đúng, và cửa sổ
đo có `draws` > 2000. Gửi lại bảng summary và 3 dòng cuối của
`bench\runs\pilot\*\run.log` nếu có lỗi.

## 3. Phase 1: parity rc.4 vs dev (khoảng 55 phút)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase1.ps1
```

Script tự chạy 2 warm-up (bỏ), rồi 3 lần đo cho mỗi cặp build/mode:
`rc4`/`dev` × `raw`/`cap60-fg`. Cuối cùng nó tự kiểm tra session và in bảng.
Không cần ngồi canh, nhưng đừng mở game/tool khác trong lúc chạy.

Gửi lại: output cuối cùng và `bench\runs\phase1-*\summary.md`.

## 4. Phase 2: screening 8 patch (khoảng 100 phút)

Chỉ chạy sau khi Phase 1 xong và mình đã xác nhận baseline.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase2-screening.ps1
```

Mỗi patch chạy `raw` 3 lần, so với baseline `dev` `raw`. Patch chỉ được giữ nếu
tăng **≥ 3%** và p95 không tệ hơn **0.5 ms**. Script tự kiểm tra session.

Gửi lại: output cuối cùng và `bench\runs\phase2-screen-*\summary.md`.

## 5. Phase 2: validation (khoảng 6 phút mỗi patch)

Sau khi mình chọn các patch đạt, chạy (thay tên patch):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File bench\run-phase2-validate.ps1 `
  -Patches geometry-whole-14g,barrier-coalesce
```

Mỗi run đo `t+100..t+190`, rồi giữ cửa sổ mở tới `t+260`. Trong khoảng cuối
này, bạn mở **F7** và kiểm tra: menu Menyoo hiện, tiếng Việt đúng, DLSS FG 2x
vẫn bật, không giật mới. Gửi lại output và ảnh menu nếu được.

Harness tự chép binary đang đo thành `runtime\bin\larp.exe` rồi khôi phục bản
dev sau mỗi run. Đừng đổi tên `larp.exe` hay `larp-dev-original.exe`; đây là
cách giữ đúng profile NVIDIA và Menyoo cho mọi bản. Nếu preflight báo
`dev restore` thất bại, gửi nguyên output cho mình.

## Tóm tắt những gì cần gửi

- Ảnh Ocean Beach sau `city-setup`.
- Tên slot save đã tạo (phải là `BENCH-CITY`).
- Summary của pilot.
- Summary của Phase 1.
- Summary của Phase 2 screening.
- Kết quả validation + xác nhận Menyoo / tiếng Việt / FG 2x.

Có thể dừng sau bất kỳ phase nào; chỉ cần gửi kết quả trước khi chuyển phase.
