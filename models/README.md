# GAMA CMEI — Mobile Charging Robots + Federated Learning

## Thành phần

- `Main.gaml`: khởi tạo mô phỏng, bản đồ, xe, trạm và đội robot.
- `Traffic.gaml`: species giao thông, `chargerbot`, `elecar`, hành vi sạc và TCP client.
- `edge_server.py`: TCP server cho GAMA (port 3001), DQN cục bộ, metrics và đồng bộ Cloud.
- `cloud_server.py`: TCP server (port 4001), tổng hợp FedAvg cho scoring vector và DQN.

Các file GAML được lấy từ `Main(2).gaml` và `Traffic(2).gaml`, là cặp có species `chargerbot` và tích hợp socket. Tên file được đổi thành `Main.gaml` / `Traffic.gaml` để khớp câu lệnh `import "Traffic.gaml"` trong Main.

## Luồng mô phỏng

1. GAMA tạo xe điện, trạm và các `chargerbot`.
2. Xe đến nơi thì đỗ lại. Khi đang đỗ:
   - SoC ≤ `station_required_threshold` (mặc định 20%) → xe **ưu tiên vào charging_station** (cổng sạc, hàng chờ FIFO, sạc tới `station_charge_target_soc`), rồi đi tiếp hành trình.
   - Xe cá nhân đỗ tại điểm hoạt động (làm việc, ăn uống, giải trí: mọi điểm đến khác nhà), **ở bất kỳ giờ nào** → **gửi yêu cầu sạc** (`pending_charge_requests`), trừ khi pin đã ≥ `private_charge_target_soc − activity_request_margin` (mặc định 98%). Tắt bằng `request_at_activity_stops`.
   - Xe cá nhân đỗ ở nhà: gọi robot khi SoC < `private_charge_request_threshold` (80%). Taxi: khi SoC < `taxi_charge_request_threshold` (30%).
   - Xe đang chạy mà SoC rơi xuống ngưỡng trạm → rẽ thẳng vào trạm.
3. Mỗi bước, GAMA gửi một `dispatch_request` (các yêu cầu đang chờ + robot rảnh) lên Edge; **Edge chọn robot** cho từng yêu cầu và trả `dispatch_response`. GAMA kiểm tra lại (xe vẫn chờ, robot vẫn rảnh) rồi giao việc.
4. Robot lái tới xe và sạc **cho đến khi xe phải di chuyển** (lịch trình của xe chọn điểm đến mới → `depart_destination` dừng dịch vụ), hoặc tới khi xe đạt SoC mục tiêu / robot cạn pin. Xe rời đi khi robot còn đang trên đường thì lượt đó bị huỷ.
   - Taxi: sau mỗi cuốc chờ cuốc kế tiếp `taxi_wait_min..taxi_wait_max` phút; robot sạc trong khoảng chờ đó.
   - Xe cá nhân: rời đi theo lịch làm việc/giải trí; xe về nhà buổi tối có thể được sạc qua đêm tới sáng.
5. Robot gửi `job_completed` (kèm `reason`, `energy_delivered`) và `battery_check` đến Edge.
6. Edge lưu transition DQN cục bộ, huấn luyện khi đủ replay samples và định kỳ gửi model parameters cùng thống kê lên Cloud.
7. Cloud tổng hợp các mô hình cùng kiến trúc bằng Federated Averaging, có trọng số theo `n_samples`, rồi trả phiên bản global mới cho Edge.
8. Edge tải trọng số global vào Q-network cục bộ. Dữ liệu replay thô không được gửi lên Cloud.

## Cài đặt và chạy

Yêu cầu: GAMA Platform tương thích với cú pháp của mô hình; Python 3.10–3.12 được khuyến nghị cho môi trường PyTorch trên Windows. Nếu dùng bản Python khác, kiểm tra wheel PyTorch tương ứng.

Mở terminal tại thư mục này:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
python -m pip install torch
```

Mở terminal 1, chạy Cloud trước:

```powershell
python cloud_server.py
```

Mở terminal 2, chạy Edge:

```powershell
python edge_server.py
```

Mở `Main.gaml` trong GAMA, bảo đảm các shapefile và CSV đầu vào vẫn ở đúng vị trí tương đối mà mô hình đang dùng (thư mục `../includes/` theo đường dẫn gốc), sau đó chạy experiment GUI phù hợp. Không chạy batch experiment nếu muốn quan sát trực tiếp agent.

## Cấu hình mạng

- GAMA → Edge: `localhost:3001` (được cấu hình trong species `chargerbot`).
- Edge → Cloud: `localhost:4001` (được cấu hình trong `edge_server.py`).
- Nếu chạy GAMA/Edge/Cloud trên các máy khác nhau, đổi host tương ứng và mở firewall port phù hợp.

## Kiểm tra nhanh

- Console GAMA mặc định chỉ in dòng `[dbg]` (mỗi 100 cycle), cảnh báo `[DISPATCH]` và lỗi. Bật `Verbose Console Log` (`verbose_log`) để in lại log từng chuyến đi và từng bước tự sạc của robot.

- Edge console nên hiển thị `DQN available: True`.
- Khi GAMA kết nối, Edge sẽ ghi log `chargerbot connected`.
- Khi đủ số mẫu, Cloud sẽ ghi nhận `edge_01` và phiên bản scoring/DQN tăng.
- Muốn thấy FedAvg từ nhiều Edge, mỗi Edge phải có `EDGE_ID` khác nhau và kết nối cùng Cloud. Chạy nhiều Edge trên một máy cần đổi port GAMA cho từng instance và sửa cấu hình trong GAML tương ứng.

## Giao thức GAMA ↔ Edge (quan trọng)

- Client TCP của GAMA 1.9.3 đọc bằng `readLine()`: **mọi phản hồi từ Edge phải kết thúc bằng `\n`** (`send_json` trong `edge_server.py`). Chiều GAMA → Edge ở chế độ `raw` không có dấu phân tách; Edge tách bằng `parse_json_stream`.
- GAMA dùng **một socket chung** cho tất cả chargerbot cùng `host:port` và phát mọi phản hồi tới mọi bot; mỗi bot lọc theo `request_id` và phải đọc hết hàng đợi mỗi bước (`loop while: has_more_message()`).
- GAMA gửi: `dispatch_request`, `battery_check` (sau mỗi lượt phục vụ và sau khi tự sạc xong), `job_completed`, `metrics_update` (quãng đường), `recharge_start`, `recharge_end`.
- `dispatch_request` = `{batch_id, requests:[{request_id, vehicle_id, vehicle_type, battery, target_soc, wait_cycles, x, y}], idle_bots:[{bot_id, battery, x, y}]}`. Edge trả `dispatch_response` = `{batch_id, assignments:[{request_id, bot_id, distance_km}], unassigned:[...]}`. Mỗi lúc chỉ có một batch chờ phản hồi; Edge im lặng quá `dispatch_timeout_cycles` bước thì batch bị bỏ và (nếu `edge_dispatch_fallback = true`) GAMA tạm giao robot rảnh gần nhất. Số lượt giao bởi Edge / dự phòng in trong log `[dbg]`.
- Cách Edge ghép cặp: xét yêu cầu có pin thấp trước (rồi tới yêu cầu chờ lâu); với mỗi yêu cầu chọn robot có điểm `w0·1/khoảng_cách_km + w1·mức_đủ_năng_lượng` cao nhất; bỏ qua robot pin ≤ 25% hoặc vừa được bảo `return_to_base`.
- Mỗi `battery_check` tạo một transition DQN `(s, a, r, s')` từ lần kiểm tra trước của cùng bot; đủ `REPORT_EVERY_N_REQUESTS` mẫu thì Edge gửi Q-network lên Cloud để FedAvg.
- Log Edge in `|θ|` và `Δ|θ|` của Q-network sau mỗi lần nạp mô hình global để thấy trọng số thay đổi. Scoring weights 4 chiều vẫn là hằng số `[1,1,1,1]` (chưa có bước học).

## Lưu ý kỹ thuật / giới hạn hiện tại

- Đây là bản tích hợp dựa trên các file đã gửi, chưa được chạy xác minh trong phiên GAMA thực tế. Cần kiểm tra lại cú pháp theo phiên bản GAMA cài đặt và các đường dẫn shapefile.
- Mô hình Edge hiện dùng `torch.device("cpu")`; DQN chạy CPU, không cần CUDA.
- FedAvg chỉ có ý nghĩa khi các Edge dùng cùng kiến trúc Q-network và các tham số được tổng hợp cùng phiên bản mô hình.
- Bản sửa Edge cộng thời gian kể từ lần liên lạc gần nhất vào metric `time_since_last_recharge` và cho phép các transition từ `battery_check` kích hoạt chu kỳ báo cáo FL.
- Việc phân công robot do Edge quyết định (`dispatch_request`/`dispatch_response`); GAMA chỉ tự giao khi Edge không phản hồi và `edge_dispatch_fallback = true`.
- Sạc tại trạm cho xe dùng tốc độ cổng: `kW / 60 / ev_battery_capacity_kwh × 100` % mỗi bước (mặc định pin 60 kWh). Thống kê trạm (served, waiting, charging time, power) giờ gồm cả xe điện.
- Với ngưỡng mặc định, taxi chỉ gọi robot khi SoC trong khoảng 20–30%; muốn robot gánh nhiều hơn cho trạm, tăng `taxi_charge_request_threshold`.
- Trong mô hình FL hiện tại, Cloud tổng hợp `local_weights` và `dqn_state_dict`; scoring weights khởi tạo là hằng số và chưa có optimizer/gradient riêng để học chúng. DQN là phần có huấn luyện cục bộ rõ ràng.
- Trước khi dùng cho nghiên cứu định lượng, nên bổ sung xác thực message, timeout/reconnect, kiểm thử nhiều Edge, kiểm tra tính nhất quán của số mẫu và đánh giá reward/convergence.
