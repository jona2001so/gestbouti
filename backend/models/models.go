package models

import "time"

type Store struct {
	ID             string     `json:"id"`
	DisplayID      string     `json:"displayId"`
	Name           string     `json:"name"`
	AdminLogin     string     `json:"adminLogin"`
	AdminPassword  string     `json:"adminPassword,omitempty"`
	Email          string     `json:"email"`
	Phone          string     `json:"phone,omitempty"`
	BackupEnabled  bool       `json:"backupEnabled"`
	TotalOrders    int        `json:"totalOrders"`
	TotalRevenue   float64    `json:"totalRevenue"`
	LastActivityAt *time.Time `json:"lastActivityAt"`
	CreatedAt      time.Time  `json:"createdAt"`
	UpdatedAt      time.Time  `json:"updatedAt"`
}

type Secretary struct {
	ID                  string    `json:"id"`
	StoreID             string    `json:"storeId"`
	Name                string    `json:"name"`
	Login               string    `json:"login"`
	Password            string    `json:"password,omitempty"`
	Email               string    `json:"email"`
	Role                string    `json:"role"`
	CanViewDashboard    bool      `json:"canViewDashboard"`
	CanManageProducts   bool      `json:"canManageProducts"`
	CanManageClients    bool      `json:"canManageClients"`
	CanManageOrders     bool      `json:"canManageOrders"`
	CanManagePos        bool      `json:"canManagePos"`
	CanManageStock      bool      `json:"canManageStock"`
	CanViewReports      bool      `json:"canViewReports"`
	CanViewHistory      bool      `json:"canViewHistory"`
	CanManageSettings   bool      `json:"canManageSettings"`
	CanManageSecretaries bool     `json:"canManageSecretaries"`
	CreatedAt           time.Time `json:"createdAt"`
	UpdatedAt           time.Time `json:"updatedAt"`
}

type Category struct {
	ID          string    `json:"id"`
	StoreID     string    `json:"storeId"`
	Name        string    `json:"name"`
	Description string    `json:"description"`
	Color       string    `json:"color"`
	Icon        string    `json:"icon"`
	CreatedAt   time.Time `json:"createdAt"`
	UpdatedAt   time.Time `json:"updatedAt"`
}

type Client struct {
	ID        string    `json:"id"`
	StoreID   string    `json:"storeId"`
	Name      string    `json:"name"`
	Phone     string    `json:"phone"`
	Email     string    `json:"email"`
	Address   string    `json:"address"`
	Balance   float64   `json:"balance"`
	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}

type Product struct {
	ID                string    `json:"id"`
	StoreID           string    `json:"storeId"`
	Name              string    `json:"name"`
	Description       string    `json:"description"`
	Barcode           string    `json:"barcode"`
	Price             float64   `json:"price"`
	CostPrice         *float64  `json:"costPrice"`
	CategoryID        *string   `json:"categoryId"`
	StockQuantity     int       `json:"stockQuantity"`
	DetailStock       int       `json:"detailStock"`
	MinStock          int       `json:"minStock"`
	ImagePath         string    `json:"imagePath"`
	IsActive          bool      `json:"isActive"`
	DiscountTiers     string    `json:"discountTiers"`
	PackageTiers      string    `json:"packageTiers"`
	ManualDiscountMax *float64  `json:"manualDiscountMax"`
	FixedDiscount     *float64  `json:"fixedDiscount"`
	PackagesCount     int       `json:"packagesCount"`
	CreatedAt         time.Time `json:"createdAt"`
	UpdatedAt         time.Time `json:"updatedAt"`
}

type StockMovement struct {
	ID            string    `json:"id"`
	StoreID       string    `json:"storeId"`
	ProductID     string    `json:"productId"`
	Type          string    `json:"type"`
	Quantity      float64   `json:"quantity"`
	PreviousStock *float64  `json:"previousStock"`
	NewStock      *float64  `json:"newStock"`
	Reason        string    `json:"reason"`
	Reference     string    `json:"reference"`
	UserID        *string   `json:"userId"`
	CreatedAt     time.Time `json:"createdAt"`
	UpdatedAt     time.Time `json:"updatedAt"`
}

type Order struct {
	ID            string     `json:"id"`
	StoreID       string     `json:"storeId"`
	OrderNumber   string     `json:"orderNumber"`
	Status        int        `json:"status"`
	Subtotal      float64    `json:"subtotal"`
	Tax           float64    `json:"tax"`
	Discount      float64    `json:"discount"`
	Total         float64    `json:"total"`
	TotalProfit   float64    `json:"totalProfit"`
	PaymentMethod string     `json:"paymentMethod"`
	CustomerName  string     `json:"customerName"`
	CustomerID    *string    `json:"customerId"`
	SellerName    string     `json:"sellerName"`
	PaymentStatus int        `json:"paymentStatus"`
	AmountPaid    float64    `json:"amountPaid"`
	CreatedAt     time.Time  `json:"createdAt"`
	UpdatedAt     time.Time  `json:"updatedAt"`
	Items         []OrderItem `json:"items,omitempty"`
}

type OrderItem struct {
	ID            string    `json:"id"`
	StoreID       string    `json:"storeId"`
	OrderID       string    `json:"orderId"`
	ProductID     string    `json:"productId"`
	ProductName   string    `json:"productName"`
	Quantity      float64   `json:"quantity"`
	UnitPrice     float64   `json:"unitPrice"`
	TotalPrice    float64   `json:"totalPrice"`
	CostPrice     *float64  `json:"costPrice"`
	SellByPackage bool      `json:"sellByPackage"`
	CreatedAt     time.Time `json:"createdAt"`
	UpdatedAt     time.Time `json:"updatedAt"`
}

type Settings struct {
	ID                string `json:"id"`
	StoreID           string `json:"storeId"`
	CompanyName       string `json:"companyName"`
	IsDarkMode        bool   `json:"isDarkMode"`
	LogoBase64        string `json:"logoBase64"`
	SmtpEmail         string `json:"smtpEmail"`
	SmtpPassword      string `json:"smtpPassword"`
	SmtpHost          string `json:"smtpHost"`
	SmtpPort          string `json:"smtpPort"`
	InvoiceType       string `json:"invoiceType"`
	TicketWidth       string `json:"ticketWidth"`
	TicketComment     string `json:"ticketComment"`
	AutoPrint         string `json:"autoPrint"`
	PrinterMacAddress string `json:"printerMacAddress"`
	PrinterName       string `json:"printerName"`
}

type Subscription struct {
	ID                    string     `json:"id"`
	StoreID               string     `json:"storeId"`
	IsActive              bool       `json:"isActive"`
	PlanType              int        `json:"planType"`
	IsAnnual              bool       `json:"isAnnual"`
	StartDate             *time.Time `json:"startDate"`
	ExpiryDate            *time.Time `json:"expiryDate"`
	LastPaymentDate       *time.Time `json:"lastPaymentDate"`
	ExtraSecretariesCount int        `json:"extraSecretariesCount"`
	AutoRenew             bool       `json:"autoRenew"`
	IsTrial               bool       `json:"isTrial"`
	CreatedAt             time.Time  `json:"createdAt"`
	UpdatedAt             time.Time  `json:"updatedAt"`
}

type Report struct {
	ID        string    `json:"id"`
	StoreID   string    `json:"storeId"`
	ReportKey string    `json:"reportKey"`
	Data      string    `json:"data"`
	CreatedAt time.Time `json:"createdAt"`
	UpdatedAt time.Time `json:"updatedAt"`
}

type PaymentRecord struct {
	ID        string    `json:"id"`
	StoreID   string    `json:"storeId"`
	OrderID   *string   `json:"orderId"`
	Amount    float64   `json:"amount"`
	Type      string    `json:"type"`
	CreatedAt time.Time `json:"createdAt"`
}

type LoginRequest struct {
	Login       string `json:"login"`
	Password    string `json:"password"`
	StoreID     string `json:"storeId,omitempty"`
	StoreName   string `json:"storeName,omitempty"`
	Email       string `json:"email,omitempty"`
	DisplayID   string `json:"displayId,omitempty"`
	AutoCreate  bool   `json:"autoCreate,omitempty"`
	DeviceID    string `json:"deviceId,omitempty"`
}

type LoginResponse struct {
	Token string `json:"token"`
	Store Store  `json:"store"`
	Role  string `json:"role"`
}

type APIResponse struct {
	Success bool        `json:"success"`
	Message string      `json:"message,omitempty"`
	Data    interface{} `json:"data,omitempty"`
}

type ListResponse struct {
	Items      interface{} `json:"items"`
	TotalItems int         `json:"totalItems"`
	Page       int         `json:"page"`
	PerPage    int         `json:"perPage"`
}
