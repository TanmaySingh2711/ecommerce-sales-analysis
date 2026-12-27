"""Generate the synthetic dataset for the E-commerce Sales Analysis project.

The company, customers and sales are all made up.

What the script does:
1. Builds clean base data and checks it against the rules in 01_create_tables.sql.
2. Adds a small, exact number of data problems to clean up in Objective 5.
3. Writes 6 CSV files to data/raw/.
4. Reads the files again and counts the rows and the problems.

Run from the project folder:  python scripts/generate_data.py
Only the Python standard library is used.
"""

import csv
import random
import sys
from bisect import bisect_left
from bisect import bisect_right
from collections import Counter
from datetime import date
from datetime import datetime
from datetime import timedelta
from decimal import Decimal
from itertools import accumulate
from pathlib import Path

# ---------------------------------------------------------------
# Settings
# ---------------------------------------------------------------

SEED = 42  # the same seed gives the same "random" data every time
OUTPUT_FOLDER = Path(__file__).resolve().parent.parent / "data" / "raw"

CUSTOMER_COUNT = 2000
CUSTOMERS_WITHOUT_ORDERS = 300  # 15% of customers
ORDER_COUNT = 10000
UNSOLD_PRODUCT_COUNT = 5
CANCELLED_WITHOUT_PAYMENT = 200

FIRST_SIGNUP = date(2023, 1, 1)
LAST_SIGNUP = date(2025, 11, 30)
FIRST_ORDER_DAY = date(2024, 1, 1)
LAST_ORDER_DAY = date(2025, 12, 31)
OPEN_ORDERS_FROM = date(2025, 12, 22)  # Placed and Shipped start here
NO_DELIVERY_FROM = date(2025, 12, 27)  # too recent to be delivered

# Exact number of rows for each deliberate problem
PROBLEMS = {
    "customers: exact duplicate rows": 30,
    "customers: missing city": 40,
    "customers: extra spaces in city": 25,
    "customers: wrong letter case in city": 25,
    "customers: alternative city name": 40,
    "orders: exact duplicate rows": 60,
    "orders: extra spaces in order_status": 80,
    "orders: wrong letter case in order_status": 80,
    "orders: DD-MM-YYYY date format": 1000,
    "orders: dated before customer signup": 40,
    "order_items: exact duplicate rows": 120,
    "order_items: quantity of 0 or below": 60,
    "order_items: discount above line value": 60,
    "order_items: product does not exist": 40,
    "payments: missing payment_method": 90,
    "payments: extra spaces in payment_method": 80,
    "payments: wrong letter case in payment_method": 80,
    "payments: Completed without payment_date": 70,
}

MISSING_PRODUCT_IDS = [901, 902, 903, 904, 905]

ISO_FORMAT = "%Y-%m-%d %H:%M:%S"
DAY_FIRST_FORMAT = "%d-%m-%Y %H:%M:%S"

# ---------------------------------------------------------------
# Reference lists
# ---------------------------------------------------------------

COLUMNS = {
    "customers": ["customer_id", "first_name", "last_name", "email", "city", "state", "signup_date"],
    "categories": ["category_id", "category_name"],
    "products": ["product_id", "category_id", "product_name", "list_price"],
    "orders": ["order_id", "customer_id", "order_date", "order_status"],
    "order_items": ["order_item_id", "order_id", "product_id", "quantity", "unit_price", "discount_amount"],
    "payments": ["payment_id", "order_id", "payment_method", "payment_status", "payment_date", "payment_amount"],
}

# (city, state, weight). A higher weight means more customers.
CITIES = [
    ("Mumbai", "Maharashtra", 18),
    ("Delhi", "Delhi", 16),
    ("Bengaluru", "Karnataka", 16),
    ("Hyderabad", "Telangana", 11),
    ("Pune", "Maharashtra", 9),
    ("Chennai", "Tamil Nadu", 8),
    ("Kolkata", "West Bengal", 7),
    ("Ahmedabad", "Gujarat", 5),
    ("Jaipur", "Rajasthan", 4),
    ("Lucknow", "Uttar Pradesh", 3),
    ("Surat", "Gujarat", 2),
    ("Kochi", "Kerala", 1),
]

ALTERNATIVE_CITY_NAMES = {
    "Bengaluru": "Bangalore",
    "Mumbai": "Bombay",
    "Chennai": "Madras",
    "Kolkata": "Calcutta",
}

FIRST_NAMES = [
    "Aarav", "Aditi", "Akash", "Amit", "Ananya", "Anil", "Arjun", "Asha", "Bhavna", "Deepak",
    "Divya", "Farhan", "Gaurav", "Harpreet", "Isha", "Jatin", "Kabir", "Kavya", "Kiran", "Lakshmi",
    "Manish", "Meera", "Mohit", "Neha", "Nikhil", "Pooja", "Priya", "Rahul", "Riya", "Rohan",
    "Sahil", "Sana", "Sneha", "Suresh", "Tanvi", "Usha", "Varun", "Vikram", "Yash", "Zoya",
]

LAST_NAMES = [
    "Agarwal", "Bansal", "Bhat", "Chopra", "Das", "Desai", "Dutta", "Fernandes", "Ghosh", "Gill",
    "Gupta", "Iyer", "Jain", "Joshi", "Kapoor", "Khan", "Kulkarni", "Kumar", "Malhotra", "Mehta",
    "Menon", "Mishra", "Nair", "Pandey", "Patel", "Pillai", "Rao", "Reddy", "Saxena", "Shah",
    "Sharma", "Shetty", "Sinha", "Srivastava", "Thakur", "Thomas", "Trivedi", "Varma", "Verma", "Yadav",
]

# Category name: (demand weight, [(product name, list price in INR), ...])
CATALOGUE = {
    "Electronics": (18, [
        ("Laptop 14 inch 16GB RAM", 54999), ("Smartphone 5G 128GB", 18999),
        ("Tablet 10 inch 64GB", 15999), ("Smart TV 43 inch", 27999),
        ("Wireless Earbuds", 1799), ("Bluetooth Speaker", 2499),
        ("Smart Watch", 3499), ("Power Bank 20000mAh", 1599),
        ("Wireless Mouse", 699), ("Mechanical Keyboard", 2799),
        ("USB-C Fast Charger 33W", 999), ("Webcam Full HD", 1899),
        ("External SSD 1TB", 7499), ("WiFi Router Dual Band", 2199),
        ("Noise Cancelling Headphones", 5999),
    ]),
    "Fashion": (22, [
        ("Men Cotton T-Shirt", 499), ("Men Formal Shirt", 1199),
        ("Men Slim Fit Jeans", 1599), ("Women Printed Kurta", 899),
        ("Women Silk Saree", 3499), ("Women Denim Jacket", 1999),
        ("Unisex Hoodie", 1299), ("Running Shoes", 2499),
        ("Leather Sandals", 1099), ("Canvas Sneakers", 1499),
        ("Leather Belt", 599), ("Sunglasses", 799),
        ("Handbag", 1799), ("Winter Scarf", 449),
        ("Kids Party Dress", 1149),
    ]),
    "Home & Kitchen": (16, [
        ("Bedsheet, King Size", 1299), ("Non-Stick Cookware Set, 5 Pieces", 2999),
        ("Pressure Cooker 5 Litre", 1899), ("Mixer Grinder 750W", 3299),
        ("Electric Kettle 1.5 Litre", 999), ("Air Fryer 4 Litre", 4999),
        ("Dinner Set 24 Pieces", 2199), ("Water Bottle 1 Litre", 349),
        ("LED Desk Lamp", 799), ("Storage Boxes, Pack of 4", 649),
        ("Cotton Curtains, Pack of 2", 1099), ("Wall Clock", 599),
        ("Memory Foam Pillow", 899), ("Vacuum Cleaner", 6499),
        ("Coffee Maker", 3799),
    ]),
    "Beauty & Personal Care": (14, [
        ("Face Wash 150ml", 249), ("Sunscreen SPF 50", 449),
        ("Vitamin C Serum", 599), ("Shampoo 650ml", 499),
        ("Hair Conditioner 340ml", 349), ("Body Lotion 400ml", 379),
        ("Matte Lipstick", 399), ("Kajal", 199),
        ("Beard Trimmer", 1299), ("Hair Dryer", 1499),
        ("Electric Toothbrush", 1199), ("Perfume 100ml", 899),
        ("Face Mask, Pack of 5", 299), ("Makeup Brush Set", 749),
        ("Aloe Vera Gel", 229),
    ]),
    "Grocery": (12, [
        ("Basmati Rice 5kg", 649), ("Whole Wheat Flour 10kg", 459),
        ("Sunflower Oil 5 Litre", 799), ("Toor Dal 1kg", 179),
        ("Assam Tea 1kg", 499), ("Filter Coffee 500g", 349),
        ("Almonds 500g", 549), ("Cashews 500g", 599),
        ("Honey 1kg", 399), ("Dark Chocolate, Pack of 3", 299),
        ("Breakfast Oats 1kg", 199), ("Peanut Butter 1kg", 379),
        ("Garam Masala 200g", 149), ("Cow Ghee 1 Litre", 699),
        ("Green Tea 100 Bags", 329),
    ]),
    "Books": (8, [
        ("SQL Basics Workbook", 499), ("Python for Beginners", 599),
        ("Statistics Made Simple", 549), ("Personal Finance Guide", 349),
        ("Indian History Reader", 449), ("Mystery Novel", 299),
        ("Science Fiction Novel", 349), ("Short Story Collection", 249),
        ("Vegetarian Cookbook", 599), ("Yoga Handbook", 399),
        ("Kids Picture Book", 199), ("English Grammar Guide", 379),
        ("Aptitude Practice Book", 429), ("Travel Stories", 329),
        ("Daily Planner", 299),
    ]),
    "Sports & Fitness": (6, [
        ("Yoga Mat 6mm", 799), ("Dumbbell Set 10kg", 1499),
        ("Resistance Bands Set", 599), ("Skipping Rope", 249),
        ("Cricket Bat", 1899), ("Tennis Ball, Pack of 6", 399),
        ("Football Size 5", 699), ("Badminton Racket Pair", 1199),
        ("Gym Bag", 999), ("Exercise Cycle", 11999),
        ("Foam Roller", 749), ("Protein Shaker", 299),
        ("Cycling Helmet", 1099), ("Swimming Goggles", 449),
        ("Knee Support Pair", 499),
    ]),
    "Toys & Games": (4, [
        ("Building Blocks 200 Pieces", 999), ("Remote Control Car", 1499),
        ("Wooden Puzzle", 399), ("Board Game Family Edition", 899),
        ("Soft Toy Bear", 599), ("Chess Set", 499),
        ("Art and Craft Kit", 649), ("Doll House", 2499),
        ("Playing Cards, Pack of 2", 199), ("Science Experiment Kit", 1199),
        ("Toy Train Set", 1799), ("Kids Scooter", 2299),
        ("Colouring Set", 349), ("Magnetic Tiles", 1599),
        ("Bubble Machine", 549),
    ]),
}

STATUSES = ["Placed", "Shipped", "Delivered", "Cancelled", "Returned"]
PAYMENT_METHODS = ["UPI", "Credit Card", "Debit Card", "Net Banking", "Cash on Delivery"]
PAYMENT_METHOD_WEIGHTS = [45, 15, 13, 7, 20]
PAYMENT_STATUSES = ["Pending", "Completed", "Failed", "Refunded"]

# ---------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------


def money(value):
    """Round to exactly 2 decimal places. Decimal avoids float errors."""
    return Decimal(value).quantize(Decimal("0.01"))


def line_value(item):
    """Value of an order line before discount."""
    return item["quantity"] * item["unit_price"]


def parse_date(text):
    """Read an order date in either of the two formats."""
    if text[4] == "-":
        return datetime.strptime(text, ISO_FORMAT)
    return datetime.strptime(text, DAY_FIRST_FORMAT)


def require(condition, message):
    """Stop the script if a rule is broken."""
    if not condition:
        sys.exit("STOPPED: " + message)


# ---------------------------------------------------------------
# Part 1: clean base data
# ---------------------------------------------------------------


def make_customers(rng):
    city_weights = [weight for _, _, weight in CITIES]
    signup_days = (LAST_SIGNUP - FIRST_SIGNUP).days
    customers = []
    for customer_id in range(1, CUSTOMER_COUNT + 1):
        first_name = rng.choice(FIRST_NAMES)
        last_name = rng.choice(LAST_NAMES)
        city, state, _ = rng.choices(CITIES, weights=city_weights)[0]
        customers.append({
            "customer_id": customer_id,
            "first_name": first_name,
            "last_name": last_name,
            # The ID keeps every email unique
            "email": f"{first_name}.{last_name}{customer_id}@example.com".lower(),
            "city": city,
            "state": state,
            "signup_date": FIRST_SIGNUP + timedelta(days=rng.randint(0, signup_days)),
        })
    return customers


def make_categories_and_products():
    categories = []
    products = []
    for category_name, (_, product_list) in CATALOGUE.items():
        category_id = len(categories) + 1
        categories.append({"category_id": category_id, "category_name": category_name})
        for product_name, price in product_list:
            products.append({
                "product_id": len(products) + 1,
                "category_id": category_id,
                "product_name": product_name,
                "list_price": money(price),
            })
    return categories, products


def make_order_dates(rng):
    """Pick order times with steady growth and an October-November peak."""
    days = []
    weights = []
    day = FIRST_ORDER_DAY
    while day <= LAST_ORDER_DAY:
        month_number = (day.year - 2024) * 12 + day.month - 1
        weight = 1.015 ** month_number  # about 1.5% growth per month
        if day.month in (10, 11):
            weight = weight * 1.5
        days.append(day)
        weights.append(weight)
        day = day + timedelta(days=1)

    order_dates = []
    for day in rng.choices(days, weights=weights, k=ORDER_COUNT):
        order_dates.append(datetime(
            day.year, day.month, day.day,
            rng.randint(7, 22), rng.randint(0, 59), rng.randint(0, 59),
        ))
    order_dates.sort()
    return order_dates


def make_orders(rng, customers):
    """Give each order to a customer who had already signed up."""
    order_dates = make_order_dates(rng)
    inactive_ids = set(rng.sample(range(1, CUSTOMER_COUNT + 1), CUSTOMERS_WITHOUT_ORDERS))
    active = [c for c in customers if c["customer_id"] not in inactive_ids]
    active.sort(key=lambda c: c["signup_date"])
    pairs = []

    # First, one order for every active customer, newest customers first
    free_dates = list(order_dates)
    for customer in reversed(active):
        signup = datetime.combine(customer["signup_date"], datetime.min.time())
        first_possible = bisect_left(free_dates, signup)
        position = rng.randrange(first_possible, len(free_dates))
        pairs.append((free_dates.pop(position), customer["customer_id"]))

    # Then the other orders. A higher activity weight means more frequent orders.
    signup_dates = [c["signup_date"] for c in active]
    activity = [rng.choice([0.2, 0.5, 1, 2, 5]) for _ in active]
    running_total = list(accumulate(activity))
    for order_date in free_dates:
        signed_up = bisect_right(signup_dates, order_date.date())
        target = rng.random() * running_total[signed_up - 1]
        customer = active[bisect_right(running_total, target)]
        pairs.append((order_date, customer["customer_id"]))

    pairs.sort()
    orders = []
    for order_id, (order_date, customer_id) in enumerate(pairs, start=1):
        orders.append({
            "order_id": order_id,
            "customer_id": customer_id,
            "order_date": order_date,
            "order_status": "",  # filled in by set_order_statuses
        })
    return orders


def make_price_history(rng, products):
    """Set one price per product for each half-year. The last one is the list price."""
    prices = {}
    for product in products:
        change = Decimal(rng.randint(-2, 5)) / 100  # price change per half-year
        for half in range(4):
            factor = 1 - change * (3 - half)
            rupees = round(product["list_price"] * factor)
            prices[(product["product_id"], half)] = money(rupees)
    return prices


def make_order_items(rng, orders, products):
    prices = make_price_history(rng, products)
    category_weights = [weight for weight, _ in CATALOGUE.values()]
    unsold_ids = set(rng.sample(range(1, len(products) + 1), UNSOLD_PRODUCT_COUNT))
    product_weights = []
    for product in products:
        weight = category_weights[product["category_id"] - 1] * rng.choice([1, 2, 3, 5, 8])
        if product["product_id"] in unsold_ids:
            weight = 0  # can never be chosen
        product_weights.append(weight)

    items = []
    for order in orders:
        order_date = order["order_date"]
        half = (order_date.year - 2024) * 2 + (order_date.month - 1) // 6
        discount_chance = 0.55 if order_date.month in (10, 11) else 0.30
        products_wanted = rng.choices([1, 2, 3, 4, 5], weights=[40, 28, 17, 10, 5])[0]
        chosen_ids = []
        while len(chosen_ids) < products_wanted:
            product = rng.choices(products, weights=product_weights)[0]
            if product["product_id"] not in chosen_ids:
                chosen_ids.append(product["product_id"])

        for product_id in chosen_ids:
            unit_price = prices[(product_id, half)]
            quantity = 1
            if unit_price < 5000:  # expensive products are bought one at a time
                quantity = rng.choices([1, 2, 3, 4], weights=[70, 18, 8, 4])[0]
            discount = money(0)
            if rng.random() < discount_chance:
                percent = rng.choice([5, 10, 15, 20])
                discount = money(quantity * unit_price * percent / 100)
            items.append({
                "order_item_id": len(items) + 1,
                "order_id": order["order_id"],
                "product_id": product_id,
                "quantity": quantity,
                "unit_price": unit_price,
                "discount_amount": discount,
            })
    return items


def set_order_statuses(rng, orders, items, products):
    """Mostly Delivered. Orders with Fashion items are returned more often."""
    category_names = list(CATALOGUE)
    fashion_id = category_names.index("Fashion") + 1
    fashion_products = {p["product_id"] for p in products if p["category_id"] == fashion_id}
    fashion_orders = {i["order_id"] for i in items if i["product_id"] in fashion_products}

    for order in orders:
        day = order["order_date"].date()
        # Weights are in the same order as STATUSES
        if day >= NO_DELIVERY_FROM:
            weights = [50, 40, 0, 10, 0]
        elif day >= OPEN_ORDERS_FROM:
            weights = [10, 45, 37, 8, 0]
        elif order["order_id"] in fashion_orders:
            weights = [0, 0, 82, 8, 10]
        else:
            weights = [0, 0, 88, 8, 4]
        order["order_status"] = rng.choices(STATUSES, weights=weights)[0]


def make_payments(rng, orders, items):
    order_totals = Counter()
    for item in items:
        order_totals[item["order_id"]] += line_value(item) - item["discount_amount"]

    cancelled_ids = [o["order_id"] for o in orders if o["order_status"] == "Cancelled"]
    no_payment_ids = set(rng.sample(cancelled_ids, CANCELLED_WITHOUT_PAYMENT))

    payments = []
    for order in orders:
        if order["order_id"] in no_payment_ids:
            continue
        method = rng.choices(PAYMENT_METHODS, weights=PAYMENT_METHOD_WEIGHTS)[0]
        is_cod = method == "Cash on Delivery"
        order_status = order["order_status"]

        if order_status == "Delivered":
            status = "Completed"
        elif order_status == "Returned":
            status = "Refunded"
        elif order_status == "Cancelled":
            # A cancelled Cash on Delivery order was never paid
            status = "Failed" if is_cod else rng.choice(["Refunded", "Refunded", "Failed"])
        else:
            status = "Pending" if is_cod else "Completed"

        payment_date = None
        if status in ("Completed", "Refunded"):
            if is_cod:  # paid at the door, 2 to 5 days later
                delivery_day = order["order_date"] + timedelta(days=rng.randint(2, 5))
                payment_date = delivery_day.replace(hour=rng.randint(9, 20))
            else:  # paid online, within 10 minutes
                payment_date = order["order_date"] + timedelta(seconds=rng.randint(20, 600))

        payments.append({
            "payment_id": len(payments) + 1,
            "order_id": order["order_id"],
            "payment_method": method,
            "payment_status": status,
            "payment_date": payment_date,
            "payment_amount": order_totals[order["order_id"]],
        })
    return payments


# ---------------------------------------------------------------
# Part 2: check the base data before any problem is added
# ---------------------------------------------------------------


def check_base_data(data):
    """Test every constraint in 01_create_tables.sql, plus the business rules."""
    customers = {c["customer_id"]: c for c in data["customers"]}
    categories = {c["category_id"]: c for c in data["categories"]}
    products = {p["product_id"]: p for p in data["products"]}
    orders = {o["order_id"]: o for o in data["orders"]}
    items = data["order_items"]
    payments = data["payments"]

    # Primary keys and unique constraints
    unique_values = {
        "customers PK": [c["customer_id"] for c in data["customers"]],
        "categories PK": [c["category_id"] for c in data["categories"]],
        "products PK": [p["product_id"] for p in data["products"]],
        "orders PK": [o["order_id"] for o in data["orders"]],
        "order_items PK": [i["order_item_id"] for i in items],
        "payments PK": [p["payment_id"] for p in payments],
        "uq_customers_email": [c["email"] for c in data["customers"]],
        "uq_categories_category_name": [c["category_name"].lower() for c in data["categories"]],
        "uq_order_items_order_product": [(i["order_id"], i["product_id"]) for i in items],
        "uq_payments_order_id": [p["order_id"] for p in payments],
    }
    for name, values in unique_values.items():
        require(len(values) == len(set(values)), name + " has repeated values")

    # NOT NULL: only payment_date may be empty
    for table, rows in data.items():
        for row in rows:
            for column, value in row.items():
                if column != "payment_date":
                    require(value not in (None, ""), f"{table}.{column} is empty")

    # Column lengths and the largest value for DECIMAL(10,2)
    max_lengths = {
        "first_name": 50, "last_name": 50, "email": 254, "city": 50, "state": 50,
        "category_name": 50, "product_name": 150, "order_status": 20,
        "payment_method": 20, "payment_status": 20,
    }
    for table, rows in data.items():
        for row in rows:
            for column, value in row.items():
                if column in max_lengths:
                    require(len(value) <= max_lengths[column], f"{table}.{column} is too long")
                if isinstance(value, Decimal):
                    require(value <= Decimal("99999999.99"), f"{table}.{column} is too large")

    # Foreign keys and checks
    for product in products.values():
        require(product["category_id"] in categories, "fk_products_categories")
        require(product["list_price"] > 0, "chk_products_list_price")
    for order in orders.values():
        require(order["customer_id"] in customers, "fk_orders_customers")
        require(order["order_status"] in STATUSES, "chk_orders_order_status")
        signup = customers[order["customer_id"]]["signup_date"]
        day = order["order_date"].date()
        require(signup <= day, "order before signup")
        require(FIRST_ORDER_DAY <= day <= LAST_ORDER_DAY, "order outside the period")
        if order["order_status"] in ("Placed", "Shipped"):
            require(day >= OPEN_ORDERS_FROM, "open order is too old")
    for item in items:
        require(item["order_id"] in orders, "fk_order_items_orders")
        require(item["product_id"] in products, "fk_order_items_products")
        require(0 < item["quantity"] <= 65535, "chk_order_items_quantity")
        require(item["unit_price"] > 0, "chk_order_items_unit_price")
        require(0 <= item["discount_amount"] <= line_value(item), "chk_order_items_discount_amount")
    order_totals = Counter()
    for item in items:
        order_totals[item["order_id"]] += line_value(item) - item["discount_amount"]
    require(len(order_totals) == len(orders), "an order has no items")

    allowed_payment_statuses = {
        "Delivered": ["Completed"],
        "Returned": ["Refunded"],
        "Cancelled": ["Refunded", "Failed"],
        "Placed": ["Completed", "Pending"],
        "Shipped": ["Completed", "Pending"],
    }
    for payment in payments:
        require(payment["order_id"] in orders, "fk_payments_orders")
        order = orders[payment["order_id"]]
        status = payment["payment_status"]
        require(payment["payment_method"] in PAYMENT_METHODS, "chk_payments_payment_method")
        require(status in PAYMENT_STATUSES, "chk_payments_payment_status")
        require(payment["payment_amount"] >= 0, "chk_payments_payment_amount")
        has_date = payment["payment_date"] is not None
        require(has_date == (status in ("Completed", "Refunded")), "chk_payments_payment_date")
        if has_date:
            require(payment["payment_date"] >= order["order_date"], "payment before order")
            require(payment["payment_date"].date() <= LAST_ORDER_DAY, "payment after the period")
        require(status in allowed_payment_statuses[order["order_status"]], "statuses do not match")
        if status == "Pending":
            require(payment["payment_method"] == "Cash on Delivery", "Pending must be COD")
        require(payment["payment_amount"] == order_totals[order["order_id"]], "wrong payment amount")

    # Orders without a payment must be cancelled
    paid_ids = {p["order_id"] for p in payments}
    for order in orders.values():
        if order["order_id"] not in paid_ids:
            require(order["order_status"] == "Cancelled", "a valid order has no payment")

    # Planned sizes
    buyers = {o["customer_id"] for o in orders.values()}
    delivered_ids = {o["order_id"] for o in orders.values() if o["order_status"] == "Delivered"}
    delivered_products = {i["product_id"] for i in items if i["order_id"] in delivered_ids}
    ordered_products = {i["product_id"] for i in items}
    require(len(customers) - len(buyers) == CUSTOMERS_WITHOUT_ORDERS, "customers without orders")
    require(len(products) - len(ordered_products) == UNSOLD_PRODUCT_COUNT, "unsold products")
    require(len(products) - len(delivered_products) == UNSOLD_PRODUCT_COUNT, "undelivered products")
    require(20000 <= len(items) <= 25000, "number of order items")


# ---------------------------------------------------------------
# Part 3: add deliberate problems
# ---------------------------------------------------------------


def take(pool, problem, condition=None):
    """Remove the rows for one problem from the pool, so no row gets two problems."""
    chosen = []
    remaining = []
    for row in pool:
        is_suitable = condition is None or condition(row)
        if len(chosen) < PROBLEMS[problem] and is_suitable:
            chosen.append(row)
        else:
            remaining.append(row)
    require(len(chosen) == PROBLEMS[problem], "not enough rows for " + problem)
    pool[:] = remaining
    return chosen


def add_spaces(rng, text):
    return rng.choice([" " + text, text + " ", "  " + text + " "])


def change_case(rng, text):
    versions = [text.lower(), text.upper(), text.swapcase()]
    return rng.choice([version for version in versions if version != text])


def add_duplicates(rows, chosen):
    """Put an exact copy directly after each chosen row."""
    chosen_ids = {id(row) for row in chosen}
    result = []
    for row in rows:
        result.append(row)
        if id(row) in chosen_ids:
            result.append(dict(row))
    return result


def add_customer_and_order_problems(rng, data):
    customer_pool = list(data["customers"])
    order_pool = list(data["orders"])
    rng.shuffle(customer_pool)
    rng.shuffle(order_pool)

    # Orders before signup: move the signup date to just after the first order.
    # Later orders stay valid, so exactly one order per customer is affected.
    order_history = {}
    for order in data["orders"]:
        order_history.setdefault(order["customer_id"], []).append(order)

    def second_order_is_later(customer):
        history = order_history.get(customer["customer_id"], [])
        if len(history) < 2:
            return False
        return history[1]["order_date"].date() > history[0]["order_date"].date()

    late_signups = take(customer_pool, "orders: dated before customer signup", second_order_is_later)
    affected_orders = set()
    for customer in late_signups:
        first_order, second_order = order_history[customer["customer_id"]][:2]
        gap = (second_order["order_date"].date() - first_order["order_date"].date()).days
        wait = rng.randint(1, min(gap, 30))
        customer["signup_date"] = first_order["order_date"].date() + timedelta(days=wait)
        affected_orders.add(first_order["order_id"])
    order_pool = [o for o in order_pool if o["order_id"] not in affected_orders]

    for customer in take(customer_pool, "customers: missing city"):
        customer["city"] = ""
    for customer in take(customer_pool, "customers: extra spaces in city"):
        customer["city"] = add_spaces(rng, customer["city"])
    for customer in take(customer_pool, "customers: wrong letter case in city"):
        customer["city"] = change_case(rng, customer["city"])
    renamed = take(
        customer_pool,
        "customers: alternative city name",
        lambda c: c["city"] in ALTERNATIVE_CITY_NAMES,
    )
    for customer in renamed:
        customer["city"] = ALTERNATIVE_CITY_NAMES[customer["city"]]
    duplicates = take(customer_pool, "customers: exact duplicate rows")
    data["customers"] = add_duplicates(data["customers"], duplicates)

    for order in take(order_pool, "orders: extra spaces in order_status"):
        order["order_status"] = add_spaces(rng, order["order_status"])
    for order in take(order_pool, "orders: wrong letter case in order_status"):
        order["order_status"] = change_case(rng, order["order_status"])
    for order in take(order_pool, "orders: DD-MM-YYYY date format"):
        order["order_date"] = order["order_date"].strftime(DAY_FIRST_FORMAT)
    duplicates = take(order_pool, "orders: exact duplicate rows")
    data["orders"] = add_duplicates(data["orders"], duplicates)


def add_item_problems(rng, data):
    """Use at most one problem line per order, and only orders with a payment.

    The payment amount then still shows what the correct line should add up to.
    """
    paid_ids = {p["order_id"] for p in data["payments"]}
    items_per_order = Counter(i["order_id"] for i in data["order_items"])
    shuffled = list(data["order_items"])
    rng.shuffle(shuffled)
    pool = []
    seen_orders = set()
    for item in shuffled:
        if item["order_id"] in paid_ids and item["order_id"] not in seen_orders:
            pool.append(item)
            seen_orders.add(item["order_id"])

    def has_no_discount(item):
        return item["discount_amount"] == 0

    def has_other_items(item):
        return items_per_order[item["order_id"]] >= 2

    for item in take(pool, "order_items: quantity of 0 or below", has_no_discount):
        item["quantity"] = rng.choice([0, -1, -2])
    for item in take(pool, "order_items: discount above line value"):
        item["discount_amount"] = line_value(item) + money(rng.randint(10, 500))
    for item in take(pool, "order_items: product does not exist", has_other_items):
        item["product_id"] = rng.choice(MISSING_PRODUCT_IDS)
    duplicates = take(pool, "order_items: exact duplicate rows")
    data["order_items"] = add_duplicates(data["order_items"], duplicates)


def add_payment_problems(rng, data):
    pool = list(data["payments"])
    rng.shuffle(pool)

    def is_completed_online(payment):
        is_online = payment["payment_method"] != "Cash on Delivery"
        return is_online and payment["payment_status"] == "Completed"

    for payment in take(pool, "payments: Completed without payment_date", is_completed_online):
        payment["payment_date"] = None
    for payment in take(pool, "payments: missing payment_method"):
        payment["payment_method"] = ""
    for payment in take(pool, "payments: extra spaces in payment_method"):
        payment["payment_method"] = add_spaces(rng, payment["payment_method"])
    for payment in take(pool, "payments: wrong letter case in payment_method"):
        payment["payment_method"] = change_case(rng, payment["payment_method"])


# ---------------------------------------------------------------
# Part 4: write the files, then read them again and check
# ---------------------------------------------------------------


def write_files(data):
    OUTPUT_FOLDER.mkdir(parents=True, exist_ok=True)
    for table, columns in COLUMNS.items():
        path = OUTPUT_FOLDER / f"{table}.csv"
        with open(path, "w", encoding="utf-8", newline="") as file:
            writer = csv.DictWriter(file, fieldnames=columns, lineterminator="\n")
            writer.writeheader()
            writer.writerows(data[table])  # None is written as an empty field


def read_files():
    data = {}
    for table in COLUMNS:
        with open(OUTPUT_FOLDER / f"{table}.csv", encoding="utf-8", newline="") as file:
            data[table] = list(csv.DictReader(file))
    return data


def count_duplicates(rows):
    return len(rows) - len({tuple(row.values()) for row in rows})


def count_spaces(rows, column):
    return sum(row[column] != row[column].strip() for row in rows)


def count_wrong_case(rows, column, correct_values):
    """Right letters and no extra spaces, but the wrong capital letters."""
    lower_values = [value.lower() for value in correct_values]
    total = 0
    for row in rows:
        value = row[column]
        if value.lower() in lower_values and value not in correct_values:
            total += 1
    return total


def count_problems(data):
    """Count every problem using only what is in the files."""
    customers = data["customers"]
    orders = data["orders"]
    items = data["order_items"]
    payments = data["payments"]
    city_names = [city for city, _, _ in CITIES]
    product_ids = {p["product_id"] for p in data["products"]}
    signups = {c["customer_id"]: date.fromisoformat(c["signup_date"]) for c in customers}

    bad_quantity = 0
    bad_discount = 0
    for item in items:
        quantity = int(item["quantity"])
        if quantity <= 0:
            bad_quantity += 1
        elif Decimal(item["discount_amount"]) > quantity * Decimal(item["unit_price"]):
            bad_discount += 1

    before_signup = 0
    for order in orders:
        if parse_date(order["order_date"]).date() < signups[order["customer_id"]]:
            before_signup += 1

    completed_without_date = 0
    for payment in payments:
        if payment["payment_status"] == "Completed" and payment["payment_date"] == "":
            completed_without_date += 1

    old_names = ALTERNATIVE_CITY_NAMES.values()
    return {
        "customers: exact duplicate rows": count_duplicates(customers),
        "customers: missing city": sum(c["city"] == "" for c in customers),
        "customers: extra spaces in city": count_spaces(customers, "city"),
        "customers: wrong letter case in city": count_wrong_case(customers, "city", city_names),
        "customers: alternative city name": sum(c["city"] in old_names for c in customers),
        "orders: exact duplicate rows": count_duplicates(orders),
        "orders: extra spaces in order_status": count_spaces(orders, "order_status"),
        "orders: wrong letter case in order_status": count_wrong_case(orders, "order_status", STATUSES),
        "orders: DD-MM-YYYY date format": sum(o["order_date"][2] == "-" for o in orders),
        "orders: dated before customer signup": before_signup,
        "order_items: exact duplicate rows": count_duplicates(items),
        "order_items: quantity of 0 or below": bad_quantity,
        "order_items: discount above line value": bad_discount,
        "order_items: product does not exist": sum(i["product_id"] not in product_ids for i in items),
        "payments: missing payment_method": sum(p["payment_method"] == "" for p in payments),
        "payments: extra spaces in payment_method": count_spaces(payments, "payment_method"),
        "payments: wrong letter case in payment_method": count_wrong_case(
            payments, "payment_method", PAYMENT_METHODS
        ),
        "payments: Completed without payment_date": completed_without_date,
    }


def print_report(data, base_sizes):
    all_passed = True

    print("\nRows in each file, without the header")
    print(f"{'file':<20}{'base':>8}{'expected':>10}{'found':>8}  result")
    for table in COLUMNS:
        expected = base_sizes[table] + PROBLEMS.get(f"{table}: exact duplicate rows", 0)
        found = len(data[table])
        result = "PASS" if found == expected else "FAIL"
        all_passed = all_passed and found == expected
        print(f"{table + '.csv':<20}{base_sizes[table]:>8}{expected:>10}{found:>8}  {result}")

    print("\nDeliberate problems")
    print(f"{'problem':<48}{'expected':>8}{'found':>8}  result")
    counts = count_problems(data)
    for problem, expected in PROBLEMS.items():
        found = counts[problem]
        result = "PASS" if found == expected else "FAIL"
        all_passed = all_passed and found == expected
        print(f"{problem:<48}{expected:>8}{found:>8}  {result}")

    product_ids = {p["product_id"] for p in data["products"]}
    unsold = product_ids - {i["product_id"] for i in data["order_items"]}
    all_passed = all_passed and len(unsold) == UNSOLD_PRODUCT_COUNT
    unsold_text = ", ".join(sorted(unsold, key=int))
    print(f"\nProducts never sold: {len(unsold)} (product IDs {unsold_text})")
    require(all_passed, "the files do not match the expected counts")
    print("All checks passed.")


def main():
    rng = random.Random(SEED)

    customers = make_customers(rng)
    categories, products = make_categories_and_products()
    orders = make_orders(rng, customers)
    items = make_order_items(rng, orders, products)
    set_order_statuses(rng, orders, items, products)
    payments = make_payments(rng, orders, items)
    data = {
        "customers": customers,
        "categories": categories,
        "products": products,
        "orders": orders,
        "order_items": items,
        "payments": payments,
    }

    check_base_data(data)
    print("Base data: every constraint and business rule passed.")
    base_sizes = {table: len(rows) for table, rows in data.items()}

    add_customer_and_order_problems(rng, data)
    add_item_problems(rng, data)
    add_payment_problems(rng, data)

    write_files(data)
    print_report(read_files(), base_sizes)


if __name__ == "__main__":
    main()
