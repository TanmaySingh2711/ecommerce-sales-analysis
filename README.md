# E-commerce Sales Analysis

A MySQL project that cleans two years of online store data and shows which products, cities and customers bring in the revenue.

> The store is fictional and the data is synthetic. A script in this repository creates it, so the results are not facts about a real market.

## Preview

One of the results: customers grouped by how recently, how often and how much they buy.

![Query result with 6 customer segments, their customers, average values and revenue share](docs/images/result_rfm_segments.png)

The best group, Champions, is about 17% of buyers but brings in about 44% of revenue. See [Screenshots](#screenshots) for more.

## Table of Contents

- [Overview](#overview)
- [Problem Statement](#problem-statement)
- [Objectives](#objectives)
- [Key Features](#key-features)
- [Tech Stack](#tech-stack)
- [How It Works](#how-it-works)
- [Database Design](#database-design)
- [Project Structure](#project-structure)
- [Requirements](#requirements)
- [Installation](#installation)
- [Configuration](#configuration)
- [How to Run](#how-to-run)
- [Usage](#usage)
- [Business Questions](#business-questions)
- [Customer Segmentation](#customer-segmentation)
- [Dataset](#dataset)
- [Results](#results)
- [Screenshots](#screenshots)
- [Limitations](#limitations)
- [Documentation](#documentation)
- [Tests](#tests)
- [Contributing](#contributing)
- [License](#license)
- [Author](#author)

## Overview

Raw sales data is rarely ready to use. This project shows the full path from messy CSV files to answers you can trust.

It loads the files into MySQL, cleans them, and answers 15 business questions with SQL. Every change to the data is recorded, and separate scripts check the results.

With it, you can:

- build the whole database with one command
- see how each data problem was found and fixed
- run the queries and compare your results with the documented ones
- get a sales report for any period and category

There is no app or website. You run the SQL in MySQL Workbench and read the results there.

## Problem Statement

The store keeps records of its customers, products, orders and payments. But the raw data has duplicate rows, mixed date formats, different spellings and missing values. Totals taken straight from it would be wrong.

The store also has no clear view of what matters most. Which products sell best? Which customers come back? Is revenue growing? This project cleans the data first and then answers those questions.

## Objectives

- Clean the raw data and keep a record of every change.
- Store the clean data in tables that reject invalid values.
- Use one definition of revenue everywhere.
- Answer 15 questions about sales, products and customers.
- Check the answers with separate queries.

## Key Features

- **Data generator:** creates the same six CSV files every time.
- **Staging tables:** keep an untouched copy of the raw data.
- **Cleaning log:** saves the old and new value of every change.
- **Rejected rows table:** keeps order lines that could not be used, with the reason.
- **Sales analysis:** covers revenue, monthly growth, top products, cities and payment methods.
- **Customer segments:** puts each buyer in one of 6 groups.
- **Reusable views:** 5 views for sales, months, categories, products and customers.
- **Sales report procedure:** returns a summary and the top 5 products for a chosen period.
- **Check scripts:** compare the results with expected values and show whether each check passed.
- **One-command setup:** builds the whole database and stops if a check fails.

## Tech Stack

| Part | Used for |
|---|---|
| MySQL 8.0 | Database, cleaning and analysis |
| MySQL Workbench 8.0 | Running the scripts and viewing results |
| Python 3 | Generating the CSV files and running the setup, with the standard library only |
| pytest and ruff | Testing and checking the Python code |
| GitHub Actions | Building and checking the project after every push to `main` |

The SQL uses joins, subqueries, CTEs, window functions, transactions, constraints, views, a stored procedure and an index.

## How It Works

```text
Python generator
      |
      v
6 CSV files  -->  Staging tables  -->  Working tables  -->  Final tables
                  (raw copy)           (cleaned here)       (strict rules)
                                                                 |
                                              +------------------+------------------+
                                              |                                     |
                                              v                                     v
                                     15 analysis questions                Views and procedure
```

1. **Generate:** the Python script creates the data and adds known problems to it.
2. **Load:** the CSV files go into staging tables. Every CSV column is stored as text, so no row is rejected.
3. **Inspect:** a read-only script counts the problems.
4. **Clean:** the data is copied to working tables and fixed there. The staging tables are not changed.
5. **Store:** the clean rows move to the final tables in one transaction. Either all tables load, or none do.
6. **Analyse:** the queries read only the final tables.
7. **Check:** separate scripts calculate the main totals again and compare them.

Revenue is always `quantity * unit_price - discount_amount`, for **delivered orders only**.

## Database Design

![ER diagram with 6 tables: customers, orders, payments, order_items, products and categories](docs/images/er_diagram.png)

| Table | One row is | Rows after cleaning |
|---|---|---:|
| `customers` | One registered customer | 2,000 |
| `categories` | One product category | 8 |
| `products` | One product | 120 |
| `orders` | One order | 10,000 |
| `order_items` | One product in an order | 21,110 |
| `payments` | One payment for an order | 9,800 |

See [database design](docs/02_database_design.md) for all columns, keys and rules.

## Project Structure

```text
ecommerce-sales-analysis/
├── data/                      6 raw CSV files
├── docs/                      Design, cleaning rules, results, insights and images
├── scripts/
│   ├── generate_data.py       Creates the CSV files
│   └── setup_database.py      Runs all SQL scripts and reads their checks
├── sql/
│   ├── 01 to 04               Create the tables, load and inspect the raw data
│   ├── 05 to 07               Clean, store and check the data
│   ├── 08 to 10               Answer and check the 15 questions
│   └── 11 to 13               Views, procedure, index test and final checks
├── tests/                     Tests for the two Python scripts
├── .github/workflows/ci.yml   Automatic checks on GitHub
├── setup.bat                  Starts the setup on Windows
├── pyproject.toml             Tools for development and their settings
├── LICENSE
├── CLAUDE.md                  Rules for the AI assistant used in this project
└── README.md
```

## Requirements

- **MySQL Server 8.0.** Tested with 8.0.46.
- **MySQL Workbench 8.0**, to run the queries and see the results.
- **Python 3.10 or newer**, for the one-command setup and the data generator. No Python packages are needed.
- **A MySQL user** who can create databases and change the `local_infile` setting, such as `root` on your own computer.

## Installation

These steps are for the author and for people with written permission. See [License](#license).

1. On GitHub, click **Code**, then **Download ZIP**. Extract the files.
2. Install MySQL Server and MySQL Workbench if you do not have them. The [loading guide](docs/03_data_loading.md#3-set-up-mysql-and-load-the-files) can help.
3. Make sure that the MySQL server is running.

The CSV files are already included, so you do not need to create them.

## Configuration

The one-command setup needs no configuration file. It connects to `127.0.0.1`, port `3306`, as the user `root`. You can change this with options:

| Option | What it sets | Default |
|---|---|---|
| `--host` | Address of the MySQL server | `127.0.0.1` |
| `--port` | Port of the MySQL server | `3306` |
| `--user` | MySQL user name | `root` |
| `--database` | Name of the new database | `ecommerce_sales` |
| `--mysql` | Location of the `mysql` program, if it is not found | Found automatically |

**Password:** the setup asks for it when it starts and never saves it. For automatic runs, you can put it in the `MYSQL_PWD` environment variable instead. Do not write it in a project file.

## How to Run

### Option 1: one command

Open a terminal in the project folder.

On Windows:

```powershell
.\setup.bat
```

On Linux or macOS:

```bash
python3 scripts/setup_database.py
```

Enter your MySQL password when it asks. The setup then runs all 13 SQL scripts and reads their 215 checks. If a script or a check fails, it stops and tells you where.

When it is finished, you see:

```text
The database ecommerce_sales is ready. All 215 checks passed.
```

The setup never changes an existing database. If `ecommerce_sales` already exists, choose another name:

```powershell
.\setup.bat --database ecommerce_copy
```

### Option 2: step by step in Workbench

Use this if you want to see the result of every script.

**First, prepare the import:**

1. Copy `sql/02_load_staging_data.sql` to `sql/local_load.sql`. In the copy, replace every `C:/path/to/` with the location of your project folder. Use forward slashes. Git ignores this copy, so your path stays private.
2. Edit your Workbench connection. In the **Advanced** tab, add `OPT_LOCAL_INFILE=1` to the **Others** box and reconnect.
3. Run `SET GLOBAL local_infile = 1;` so that MySQL accepts local files.

**Then run the scripts in this order.** Open each one with **File > Open SQL Script** and press **Ctrl+Shift+Enter**.

| Step | Scripts | What happens |
|---:|---|---|
| 1 | `01` | Creates the database and its tables. Run it only once. |
| 2 | `local_load.sql` | Loads the CSV files. |
| 3 | `03`, `04` | Checks the load and lists the data problems. |
| 4 | `05`, `06`, `07` | Cleans the data, fills the final tables and checks them. |
| 5 | `08`, `09`, `10` | Answers the questions and checks the answers. |
| 6 | `11` | Creates the views and the sales report procedure. |
| 7 | `12` | Tests the index. **Run one part at a time, from A to E.** |
| 8 | `13` | Runs the final checks. |

Good to know:

- After step 2, run `SET GLOBAL local_infile = 0;` to switch local files off again.
- Every check should show `PASS`. In script `04` it shows `OK`.
- Script `03` expects empty final tables, so run it before script `06`.
- If script `06` fails, run `ROLLBACK;` in the same tab.

If the CSV files do not load, see [troubleshooting](docs/03_data_loading.md#7-troubleshooting).

## Usage

Open a new SQL tab in Workbench and choose the database:

```sql
USE ecommerce_sales;
```

**Get a sales report.** Give a start date, an end date and a category. Use `NULL` for all categories.

```sql
CALL sp_sales_report('2025-11-01', '2025-11-30', NULL);
CALL sp_sales_report('2025-01-01', '2025-12-31', 'Electronics');
```

The first call returns this summary, followed by the top 5 products:

| Delivered orders | Customers | Units sold | Revenue (INR) | Revenue per order (INR) |
|---:|---:|---:|---:|---:|
| 576 | 472 | 1,751 | 3,198,944.40 | 5,553.72 |

The procedure shows a clear error if a date is missing, the dates are reversed or the category does not exist.

**Query a view.** This example shows revenue by city:

```sql
SELECT city, ROUND(SUM(line_revenue), 2) AS revenue
FROM vw_delivered_sales
GROUP BY city
ORDER BY revenue DESC;
```

| View | What it shows |
|---|---|
| `vw_delivered_sales` | Every product line of a delivered order |
| `vw_monthly_sales` | Revenue, average order value and growth by month |
| `vw_category_performance` | Sales and cancellation/return rate by category |
| `vw_product_performance` | Sales and rank by product, including unsold products |
| `vw_customer_rfm` | Scores and segment for each buyer |

## Business Questions

**Sales, products and orders**, answered in [08_sales_analysis.sql](sql/08_sales_analysis.sql):

1. What are the total revenue, orders and purchasing customers?
2. Which categories bring in the most revenue?
3. Which 10 products bring in the most revenue?
4. Which cities bring in the most revenue?
5. How are orders and revenue split by payment method?
6. How do revenue and orders change each month?
7. What is the average order value, overall and by month?
8. How many orders are cancelled or returned?
9. Which products were never sold?
10. Which customers spend more than average?

**Growth, ranking and customers**, answered in [09_advanced_analysis.sql](sql/09_advanced_analysis.sql):

11. How much does revenue grow from month to month?
12. What are the top 3 products in each category?
13. How many customers buy again, and how much revenue do they bring in?
14. How does total revenue add up over time?
15. Which groups of customers are there?

All answers are in the [analysis results](docs/05_analysis_results.md).

## Customer Segmentation

The project uses a simple method called **RFM**. It looks at three things for each buyer:

- **Recency:** days since the last delivered order
- **Frequency:** number of delivered orders
- **Monetary:** total amount spent

Each one gets a score from 1 to 5, where 5 is best. The scores compare customers with each other. SQL rules then put each customer in the first segment that matches. No machine learning is used.

| Segment | Rule, checked from top to bottom |
|---|---|
| Champions | Recency, frequency and monetary are all 4 or 5 |
| Loyal Customers | Recency 3 or more, frequency 4 or more |
| Recent Low-Frequency | Recency 4 or more, frequency 2 or less |
| At Risk | Recency 2 or less, frequency 3 or more |
| Potential Loyalists | Recency 3 or more |
| Hibernating | Everyone else |

## Dataset

[`generate_data.py`](scripts/generate_data.py) creates the data. It covers January 2024 to December 2025, with customers in 12 Indian cities. Names are made up, emails use `example.com`, and amounts are in Indian rupees (INR).

The script adds 18 types of problems on purpose, so there is something to clean. The cleaning step:

- fixed 1,770 values
- removed 210 duplicate rows
- rejected 40 order lines because their product does not exist

Values that could not be known, such as a missing city, are stored as `Unknown`. See [data cleaning](docs/04_data_cleaning.md) for every rule.

To create the CSV files again, run this from the project folder. It replaces the files in `data/` with identical ones:

```bash
python scripts/generate_data.py
```

## Results

| Measure | Value |
|---|---:|
| Total revenue | INR 46,731,004.20 |
| Delivered orders | 8,504 |
| Purchasing customers | 1,607 |
| Average order value | INR 5,495.18 |
| Repeat customer rate | 72.74% |
| Cancellation/return rate, all placed orders | 13.94% |
| Revenue growth, 2025 over 2024 | 16.19% |

Main findings:

- **Repeat customers** bring in 94.87% of revenue.
- **Champions** are 16.68% of buyers and bring in 43.86% of revenue.
- **At Risk customers** account for 19.79% of revenue, but have not bought for 226 days on average.
- **Electronics** brings in 50.61% of revenue. One laptop alone brings in 21.42%.

**Index test:** for a query on one month, an index cut the rows read from `orders` from 10,000 to 576. The dataset is small, so this saved only about 3 ms. The query over all 24 months did not get faster.

See [insights and recommendations](docs/07_insights_and_recommendations.md) for what the store could do next.

## Screenshots

**Monthly growth:** revenue for all 24 months, compared with the previous month and the same month last year.

![Query result with monthly revenue, month-over-month growth and year-over-year growth for 24 months](docs/images/result_monthly_growth.png)

**Top products:** the 3 best products by revenue in each category. The name cut off in the image is `Non-Stick Cookware Set, 5 Pieces`.

![Query result with the top 3 products by revenue in each of the 8 categories](docs/images/result_top_products.png)

**Sales report:** the procedure call for November 2025 and its summary.

![Call of sp_sales_report for November 2025 and its summary with orders, customers, units and revenue](docs/images/result_sales_report_procedure.png)

**Index in use:** MySQL reads 576 rows through the index. This is a later run, so its times differ slightly from the [recorded test](docs/06_reuse_and_performance.md#3-index-test).

![EXPLAIN ANALYZE text that shows an index range scan reading 576 rows from orders](docs/images/result_index_explain.png)

## Limitations

- The data is synthetic. Some patterns were built in, such as higher sales in October and November and more returns for Fashion.
- There are no product costs, so profit cannot be measured.
- December 2025 looks lower than it should, because some late orders were not delivered yet.
- The 40 rejected order lines lower revenue by INR 129,617.15.
- The segment rules are a choice. Other rules would move customers between groups.
- The setup needs a MySQL server on which it can turn on `local_infile`.
- The verification scripts contain expected values for this dataset. If you change the generator settings, update them too.

## Documentation

| Document | What is in it |
|---|---|
| [Project definition](docs/01_project_definition.md) | Questions, scope and formulas |
| [Database design](docs/02_database_design.md) | Tables, keys and rules |
| [Data loading](docs/03_data_loading.md) | Data generation, MySQL setup, CSV import and common errors |
| [Data cleaning](docs/04_data_cleaning.md) | Problems, fixes and examples |
| [Analysis results](docs/05_analysis_results.md) | Answers to all 15 questions |
| [Reuse and performance](docs/06_reuse_and_performance.md) | Views, procedure and index test |
| [Insights and recommendations](docs/07_insights_and_recommendations.md) | Findings and suggested actions |

## Tests

Install the two tools and run the same Python checks as GitHub:

```bash
python -m pip install --upgrade pip
python -m pip install --group dev
ruff check .
python -m pytest
```

The tests prove that the generator still creates exactly the same CSV files and that the setup notices failed or missing checks.

On GitHub, a second job builds the whole database on a new MySQL 8.0 server. It fails if any SQL check fails. It also removes one row from the data on purpose, to prove that wrong data is refused.

## Contributing

Found a mistake or have an idea? [Open an issue](https://github.com/TanmaySingh2711/ecommerce-sales-analysis/issues) and describe it.

Please ask for permission before you work on a change, because the project is not open source. Once you have it:

1. Fork the repository and create a branch.
2. Make your change and run the tests.
3. Commit it with a short, clear message.
4. Open a pull request and explain what you changed.

Never commit passwords or personal file paths.

## License

Copyright (c) 2026 Tanmay Singh. All rights reserved.

You may view this project on GitHub, but you may not use, copy, change or share it without written permission. See [LICENSE](LICENSE).

## Author

**Tanmay Singh** | [GitHub](https://github.com/TanmaySingh2711) | [LinkedIn](https://www.linkedin.com/in/tanmaysingh2711/)
