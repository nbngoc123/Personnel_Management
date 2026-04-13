-- =======================================================================================

-- SQL SERVER SCHEMA - TỐI ƯU CHO FASTAPI (SQLALCHEMY) & MICROSERVICES

-- 1. Bỏ toàn bộ VIEW (Sẽ dùng Elasticsearch để Read)

-- 2. Đổi kiểu ID sang BIGINT cho các bảng data lớn (tương thích tốt với Python int)

-- 3. Chỉ lưu URL vật lý (S3/MinIO), không lưu file/image.

-- 4. Audit Trail đồng nhất (CreatedAt, UpdatedAt) phục vụ đồng bộ dữ liệu.

-- =======================================================================================

  

-- =========================================

-- PHÂN HỆ HỆ THỐNG (SYSTEM)

-- =========================================

CREATE TABLE [dbo].[sys_Users](

 [Id] INT IDENTITY(1,1) NOT NULL,

 [Username] NVARCHAR(100) NOT NULL UNIQUE,

 [PasswordHash] NVARCHAR(255) NOT NULL, -- FastAPI sẽ dùng thư viện passlib (Bcrypt) để băm

 [Email] NVARCHAR(150) NULL UNIQUE,

 [IsActive] BIT NOT NULL DEFAULT 1,

 [EmployeeId] BIGINT NULL, -- Khóa ngoại trỏ đến nhân viên

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [DeletedAt] DATETIME2(7) NULL,

 CONSTRAINT [PK_sys_Users] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO

  

-- =========================================

-- PHÂN HỆ DANH MỤC (CATALOGS) - Thường xuyên Cache lên Redis

-- =========================================

CREATE TABLE [dbo].[hrm_Departments](

 [Id] INT IDENTITY(1,1) NOT NULL,

 [Code] NVARCHAR(50) NOT NULL UNIQUE,

 [Name] NVARCHAR(150) NOT NULL,

 [ParentId] INT NULL,

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [DeletedAt] DATETIME2(7) NULL,

 CONSTRAINT [PK_hrm_Departments] PRIMARY KEY CLUSTERED ([Id] ASC),

 CONSTRAINT [FK_Departments_Parent] FOREIGN KEY([ParentId]) REFERENCES [dbo].[hrm_Departments] ([Id])

) ON [PRIMARY];

GO

  

CREATE TABLE [dbo].[hrm_Positions](

 [Id] INT IDENTITY(1,1) NOT NULL,

 [Title] NVARCHAR(100) NOT NULL,

 [Level] INT NULL,

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [DeletedAt] DATETIME2(7) NULL,

 CONSTRAINT [PK_hrm_Positions] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO

  

-- =========================================

-- PHÂN HỆ NHÂN SỰ LÕI (CORE HR)

-- =========================================

CREATE TABLE [dbo].[hrm_Employees](

 [Id] BIGINT IDENTITY(1,1) NOT NULL, -- Dùng BIGINT để scale thoải mái

 [EmployeeCode] NVARCHAR(50) NOT NULL UNIQUE,

 [DepartmentId] INT NULL,

 [PositionId] INT NULL,

 [IsActive] BIT NOT NULL DEFAULT 1,

 -- Cột này dùng để Kafka/Debezium tracking thay đổi đẩy sang Elasticsearch

 [Version] ROWVERSION NOT NULL,

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [DeletedAt] DATETIME2(7) NULL,

 CONSTRAINT [PK_hrm_Employees] PRIMARY KEY CLUSTERED ([Id] ASC),

 CONSTRAINT [FK_Employees_Department] FOREIGN KEY([DepartmentId]) REFERENCES [dbo].[hrm_Departments] ([Id]),

 CONSTRAINT [FK_Employees_Position] FOREIGN KEY([PositionId]) REFERENCES [dbo].[hrm_Positions] ([Id])

) ON [PRIMARY];

GO

  

-- Hồ sơ chi tiết (Mối quan hệ 1-1, SQLAlchemy sẽ dùng Lazy Load rất mượt)

CREATE TABLE [dbo].[hrm_EmployeeProfiles](

 [EmployeeId] BIGINT NOT NULL,

 [FirstName] NVARCHAR(50) NOT NULL,

 [LastName] NVARCHAR(50) NOT NULL,

 [FullName] NVARCHAR(100) NOT NULL,

 [DateOfBirth] DATE NULL,

 [Gender] BIT NULL,

 [AvatarUrl] NVARCHAR(500) NULL, -- URL trả về từ MinIO / AWS S3

 [ContactDataJson] NVARCHAR(MAX) NULL, -- Lưu JSON (SĐT, Email, Zalo...) để linh hoạt

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 CONSTRAINT [PK_hrm_EmployeeProfiles] PRIMARY KEY CLUSTERED ([EmployeeId] ASC),

 CONSTRAINT [FK_Profiles_Employee] FOREIGN KEY([EmployeeId]) REFERENCES [dbo].[hrm_Employees] ([Id]) ON DELETE CASCADE,

 CONSTRAINT [CHK_ContactJson] CHECK (ISJSON([ContactDataJson])=1 OR [ContactDataJson] IS NULL)

) ON [PRIMARY];

GO

  

-- =========================================

-- PHÂN HỆ CHẤM CÔNG (TIME & ATTENDANCE) - Nơi giao tiếp với Kafka

-- =========================================

CREATE TABLE [dbo].[tas_AttendanceLogs](

 [Id] BIGINT IDENTITY(1,1) NOT NULL,

 [EmployeeCode] NVARCHAR(50) NOT NULL,

 [DeviceCode] NVARCHAR(50) NULL,

 [Timestamp] DATETIME2(7) NOT NULL,

 [ScanType] INT NULL, -- 0: In, 1: Out

 -- Trạng thái: 0 = Nhận từ Kafka, 1 = Đã tính toán công, -1 = Dữ liệu lỗi

 [ProcessStatus] INT NOT NULL DEFAULT 0,

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 CONSTRAINT [PK_tas_AttendanceLogs] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO

  

-- Index quan trọng cho Celery Worker khi query log để tính công

CREATE NONCLUSTERED INDEX [IX_AttendanceLogs_Emp_Time] ON [dbo].[tas_AttendanceLogs] ([EmployeeCode] ASC, [Timestamp] ASC);

GO
-- =========================================

-- PHÂN HỆ NGHIỆP VỤ VN (BẢO HIỂM & THUẾ TNCN)

-- =========================================

  

-- Quản lý Thông tin Bảo hiểm (BHXH, BHYT)

CREATE TABLE [dbo].[hrm_InsuranceRecords](

 [EmployeeId] BIGINT NOT NULL,

 [SocialInsuranceNo] NVARCHAR(50) NULL, -- Số sổ BHXH

 [HealthInsuranceNo] NVARCHAR(50) NULL, -- Số thẻ BHYT

 [HealthRegCityId] INT NULL, -- ID Tỉnh/Thành phố đăng ký KCB ban đầu

 [HealthRegHospital] NVARCHAR(200) NULL, -- Nơi KCB ban đầu

 [JoinDate] DATE NULL, -- Tháng bắt đầu tham gia

 [IsActive] BIT NOT NULL DEFAULT 1,

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 CONSTRAINT [PK_hrm_InsuranceRecords] PRIMARY KEY CLUSTERED ([EmployeeId] ASC)

 -- Thêm FK tới hrm_Employees trong thực tế

) ON [PRIMARY];

GO

  

-- Quản lý Người phụ thuộc (Giảm trừ gia cảnh Thuế TNCN)

CREATE TABLE [dbo].[hrm_TaxDependents](

 [Id] BIGINT IDENTITY(1,1) NOT NULL,

 [EmployeeId] BIGINT NOT NULL,

 [FullName] NVARCHAR(100) NOT NULL,

 [DateOfBirth] DATE NOT NULL,

 [TaxCode] NVARCHAR(50) NULL, -- Mã số thuế người phụ thuộc

 [IdentityNo] NVARCHAR(50) NULL, -- CMND/CCCD/Giấy khai sinh

 [Relationship] NVARCHAR(50) NOT NULL, -- Vợ/Chồng, Con cái, Cha mẹ...

 [ValidFrom] DATE NOT NULL, -- Tháng bắt đầu giảm trừ

 [ValidTo] DATE NULL, -- Tháng kết thúc giảm trừ (NULL = vô thời hạn)

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [DeletedAt] DATETIME2(7) NULL,

 CONSTRAINT [PK_hrm_TaxDependents] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO

  

-- =========================================

-- PHÂN HỆ TUYỂN DỤNG (RECRUITMENT - ATS PIPELINE)

-- =========================================

  

-- Đợt tuyển dụng / Chiến dịch (Campaigns)

CREATE TABLE [dbo].[rec_Campaigns](

 [Id] INT IDENTITY(1,1) NOT NULL,

 [Title] NVARCHAR(200) NOT NULL,

 [DepartmentId] INT NULL,

 [PositionId] INT NULL,

 [TargetCount] INT NOT NULL DEFAULT 1, -- Số lượng cần tuyển

 [StartDate] DATE NULL,

 [EndDate] DATE NULL,

 [Status] NVARCHAR(50) NOT NULL DEFAULT 'OPEN', -- OPEN, CLOSED, HOLD

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [DeletedAt] DATETIME2(7) NULL,

 CONSTRAINT [PK_rec_Campaigns] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO

  

-- Cấu hình các bước phỏng vấn (Pipeline Stages) - Cho phép mỗi chiến dịch có quy trình riêng

CREATE TABLE [dbo].[rec_PipelineStages](

 [Id] INT IDENTITY(1,1) NOT NULL,

 [CampaignId] INT NOT NULL,

 [StageName] NVARCHAR(100) NOT NULL, -- VD: Lọc CV, Test năng lực, Phỏng vấn vòng 1, Offer

 [OrderIndex] INT NOT NULL, -- Thứ tự bước

 CONSTRAINT [PK_rec_PipelineStages] PRIMARY KEY CLUSTERED ([Id] ASC),

 CONSTRAINT [FK_Pipeline_Campaign] FOREIGN KEY([CampaignId]) REFERENCES [dbo].[rec_Campaigns] ([Id])

) ON [PRIMARY];

GO

  

-- Hồ sơ Ứng viên (Candidates)

CREATE TABLE [dbo].[rec_Candidates](

 [Id] BIGINT IDENTITY(1,1) NOT NULL,

 [CampaignId] INT NOT NULL,

 [CurrentStageId] INT NULL, -- Đang ở bước nào trong Pipeline

 [FullName] NVARCHAR(100) NOT NULL,

 [Email] NVARCHAR(150) NOT NULL,

 [PhoneNumber] NVARCHAR(20) NULL,

 [CvFileUrl] NVARCHAR(500) NULL, -- S3/MinIO Link chứa file CV (PDF/Word)

 [ReviewScore] DECIMAL(5,2) NULL, -- Điểm đánh giá trung bình

 [Status] NVARCHAR(50) NOT NULL DEFAULT 'IN_PROGRESS', -- IN_PROGRESS, HIRED, REJECTED

 [CreatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 CONSTRAINT [PK_rec_Candidates] PRIMARY KEY CLUSTERED ([Id] ASC),

 CONSTRAINT [FK_Candidate_Campaign] FOREIGN KEY([CampaignId]) REFERENCES [dbo].[rec_Campaigns] ([Id]),

 CONSTRAINT [FK_Candidate_Stage] FOREIGN KEY([CurrentStageId]) REFERENCES [dbo].[rec_PipelineStages] ([Id])

) ON [PRIMARY];

GO

  

-- =========================================

-- PHÂN HỆ TIỀN LƯƠNG ĐỘNG (DYNAMIC PAYROLL)

-- =========================================

  

-- Định nghĩa các biến số lương của từng nhân viên (Base values)

CREATE TABLE [dbo].[sal_EmployeeVariables](

 [Id] BIGINT IDENTITY(1,1) NOT NULL,

 [EmployeeId] BIGINT NOT NULL,

 [VariableCode] NVARCHAR(50) NOT NULL, -- VD: LUONG_THOA_THUAN, PHU_CAP_AN_TRUA

 [Value] DECIMAL(18,4) NOT NULL DEFAULT 0,

 [EffectiveDate] DATE NOT NULL,

 [UpdatedAt] DATETIME2(7) NOT NULL DEFAULT SYSUTCDATETIME(),

 CONSTRAINT [PK_sal_EmployeeVariables] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO

  

-- Bảng lưu trữ CÔNG THỨC LƯƠNG ĐỘNG (Excel-like Formulas)

-- Hệ thống hiện đại KHÔNG dùng SQL Server Stored Procedures để tính lương nữa

CREATE TABLE [dbo].[sal_PayrollFormulas](

 [Id] INT IDENTITY(1,1) NOT NULL,

 [TargetCode] NVARCHAR(50) NOT NULL UNIQUE, -- Mã kết quả sinh ra (VD: THUC_LINH, THUE_TNCN, LUONG_NGAY_CONG)

 [TargetName] NVARCHAR(150) NOT NULL,

 [Expression] NVARCHAR(MAX) NOT NULL, -- Chuỗi công thức: VD: "(LUONG_THOA_THUAN / NGAY_CONG_CHUAN) * NGAY_DI_LAM"

 [Type] NVARCHAR(50) NOT NULL, -- EARNING (Thu nhập), DEDUCTION (Khấu trừ), TAX (Thuế), INFO (Trung gian)

 [ExecutionOrder] INT NOT NULL, -- Thứ tự tính toán (Vì biến này có thể dùng làm input cho biến sau)

 [IsActive] BIT NOT NULL DEFAULT 1,

 CONSTRAINT [PK_sal_PayrollFormulas] PRIMARY KEY CLUSTERED ([Id] ASC)

) ON [PRIMARY];

GO