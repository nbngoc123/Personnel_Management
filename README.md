# 🚀 BÀI TOÁN: Xây dựng hệ thống HRMS hiện đại với kiến trúc Event-Driven & CQRS

## 1. 🎯 Mô tả bài toán

Trong các hệ thống HRMS truyền thống, **SQL Server thường phải xử lý toàn bộ nghiệp vụ**, bao gồm:

* Ghi dữ liệu (transaction)
* Truy vấn phức tạp (JOIN nhiều bảng)
* Search (LIKE, full-text)
* Tính toán nghiệp vụ (stored procedures)
* Render báo cáo (VIEW)

👉 Điều này dẫn đến:

* ❌ Hiệu năng kém khi dữ liệu lớn
* ❌ Khó scale khi số lượng user tăng
* ❌ Khó tích hợp với hệ thống hiện đại
* ❌ DB trở thành bottleneck

---

## 2. 🧠 Mục tiêu hệ thống

Thiết kế lại hệ thống HRMS theo hướng:

* Tách biệt **Read / Write (CQRS)**
* Áp dụng **Event-Driven Architecture**
* Tối ưu hiệu năng cho:

  * Search nhanh (<50ms)
  * High throughput (≥5000 request/s)
* Dễ mở rộng (scalable)
* Thân thiện với Python (FastAPI + SQLAlchemy)

---

## 3. ⚙️ Stack công nghệ

Hệ thống sử dụng:

* **Backend:** FastAPI (Python)
* **Database (Write):** SQL Server
* **Message Broker:** Kafka
* **Cache:** Redis
* **Search Engine:** Elasticsearch
* **Async Worker:** Celery
* **Storage:** MinIO (S3-compatible)

---

## 4. 🧩 Bài toán thiết kế Database

### ❗ Yêu cầu

Database phải:

* Chỉ tập trung vào **ghi dữ liệu (Write DB)**
* Đảm bảo **ACID**
* Thiết kế chuẩn để:

  * Map trực tiếp với ORM (SQLAlchemy)
  * Dễ maintain
* Không chứa logic phức tạp (NO business logic)

---

## 5. ✅ Giải pháp thiết kế

### 5.1 Nguyên tắc thiết kế

* ❌ Loại bỏ hoàn toàn `VIEW`
* ❌ Không dùng Stored Procedure để xử lý nghiệp vụ
* ✅ Chỉ lưu dữ liệu "clean"
* ✅ Dùng `BIGINT` cho bảng lớn
* ✅ Có `CreatedAt`, `UpdatedAt`, `DeletedAt`
* ✅ Lưu file qua URL (MinIO/S3)
* ✅ Dùng `ROWVERSION` cho tracking (CDC/Kafka)

---

## 6. 🧱 Kiến trúc hệ thống tổng thể

Hệ thống được chia thành 3 layer chính:

### 6.1 WRITE FLOW (Command)

```
Client → FastAPI → SQL Server
```

* Ghi dữ liệu qua ORM
* Đảm bảo tính toàn vẹn

---

### 6.2 EVENT FLOW

```
SQL → Kafka → Worker → (Elasticsearch / Redis / SQL)
```

* Phát event khi có thay đổi
* Đồng bộ dữ liệu sang hệ thống khác

---

### 6.3 READ FLOW (Query)

```
Client → FastAPI → Elasticsearch / Redis
```

* Không query SQL trực tiếp
* Tối ưu tốc độ đọc

---

## 7. 🔄 Data Flow chi tiết

---

## 7.1 📌 Quản lý nhân sự (Employee)

### Flow:

1. HR tạo nhân viên
2. FastAPI ghi vào SQL Server
3. Phát event `EmployeeCreated` → Kafka
4. Worker xử lý:

   * Join dữ liệu
   * Convert thành JSON phẳng
5. Đẩy vào Elasticsearch

### Khi search:

* Query → Elasticsearch
* Response < 50ms
* Không JOIN SQL

---

## 7.2 ⚡ Chấm công realtime (High Throughput)

### Bài toán:

* 5000 nhân viên check-in cùng lúc

### Flow:

1. Máy chấm công → FastAPI
2. FastAPI → Kafka (10ms)
3. Celery Worker:

   * Batch insert vào SQL
4. Job nền:

   * Tính công
   * Update trạng thái

👉 SQL không bị quá tải

---

## 7.3 ⚡ Cache dữ liệu (Redis)

### Áp dụng cho:

* Departments
* Positions
* Config hệ thống

### Flow:

* App start → load cache
* Query → Redis (~1ms)
* Update → invalidate cache

---

## 7.4 🔍 Search nâng cao (Elasticsearch)

### Use cases:

* Search nhân viên
* Search CV ứng viên
* Filter nhiều điều kiện

👉 Không dùng SQL LIKE / JOIN

---

## 7.5 📁 File Storage (MinIO)

### Flow:

1. Upload file → FastAPI
2. Upload → MinIO
3. Lưu URL vào DB

👉 DB nhẹ, dễ backup

---

## 8. 🧮 Bài toán tính lương động (Dynamic Payroll)

### Vấn đề:

* Công thức lương thay đổi liên tục
* Mỗi công ty khác nhau

---

### ❌ Cách cũ:

* Hard-code trong SQL
* Stored procedure dài hàng nghìn dòng

---

### ✅ Cách mới:

#### Lưu công thức:

```
THUC_LINH = LUONG_CO_BAN - THUE + THUONG
```

#### Thực thi:

* Celery Worker
* Parse expression bằng Python (`asteval`)
* Tính toán runtime

---

### 🎯 Ưu điểm:

* No-code / Low-code
* Linh hoạt cực cao
* Không cần sửa backend

---

## 9. 🇻🇳 Nghiệp vụ đặc thù Việt Nam

### Thuế TNCN / Bảo hiểm

* Dùng `ValidFrom`, `ValidTo`
* Không xóa dữ liệu → giữ lịch sử

---

### Config luật:

* Lưu Redis:

  * Giảm trừ gia cảnh
  * Tỷ lệ BHXH
* Update không cần deploy

---

## 10. 🧭 Tổng kết kiến trúc

| Thành phần    | Vai trò          |
| ------------- | ---------------- |
| SQL Server    | Write DB (ACID)  |
| Kafka         | Event streaming  |
| Redis         | Cache + Session  |
| Elasticsearch | Search           |
| Celery        | Async processing |
| MinIO         | File storage     |

---

## 11. 🎯 Summary

Hệ thống này giải quyết triệt để các vấn đề của HRMS truyền thống:

* 🚀 Scale tốt (horizontal scaling)
* ⚡ Hiệu năng cao
* 🔄 Tách biệt rõ read/write
* 🧩 Dễ mở rộng module
* 🧠 Linh hoạt nghiệp vụ

