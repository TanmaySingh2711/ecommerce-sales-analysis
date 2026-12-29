# E-commerce Sales Analysis

A MySQL project that cleans two years of online store data and shows what drives revenue, growth and repeat purchases.

> The store is fictional and the data is synthetic. A script in this repository generates it, so the results are not facts about a real market.

## Preview

Customers grouped by how recently, how often and how much they buy:

![Query result with 6 customer segments, their customers, average values and revenue share](images/result_rfm_segments.png)

More results are in [Screenshots](#screenshots).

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

This project takes messy sales data from CSV files, loads it into MySQL, cleans it and answers 15 business questions with SQL.

You can use it to:

- rebuild the whole database from the included files
- see how each data problem was found and fixed
- run the analysis queries and compare your results with the documented ones
- get a sales report for any period with one procedure call

There is no app or website. You run the SQL scripts in MySQL Workbench and read the results there.

## Problem Statement

The store records its customers, products, orders and payments. But the raw data has duplicates, mixed date formats, spelling differences and missing values. Totals taken directly from it would be wrong.

Even with clean data, the store has no clear view of which products, cities and customers matter most.

## Objectives

- Clean the raw data and keep a record of every change.
- Store the clean data in tables that reject invalid values.
- Use one clear definition of revenue everywhere.
- Answer 15 questions about sales, products and customers.
- Check the results with separate queries.

## Key Features

- **Data generator:** creates the same six CSV files every time.
- **Staging tables:** keep an untouched copy of the raw data.
- **Cleaning log:** saves the old and new value of every change.
- **Rejected rows table:** keeps order lines that could not be used, with the reason.
- **Sales analysis:** covers revenue, monthly growth, top products, cities and payment methods.
- **Customer segments:** puts each buyer in one of 6 groups.
- **Reusable views:** 5 views for sales, months, categories, products and customers.
- **Sales report procedure:** returns a summary and the top 5 products for a chosen period.
- **Verification scripts:** compare the results with expected values and show PASS or FAIL.
- **One-command setup:** builds the whole database and stops if any check fails.

## Tech Stack

| Part | Used for |
|---|---|
| MySQL 8.0 | Database, cleaning and analysis |
| MySQL Workbench 8.0 | Running the scripts and viewing results |
| Python 3 | Generating the CSV files and running the setup, with the standard library only |
| pytest and ruff | Testing and checking the Python code |
| GitHub Actions | Building and checking the project after every push to `main` |

The SQL includes joins, subqueries, CTEs, window functions, transactions, constraints, views, a stored procedure and an index test.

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

![ER diagram with 6 tables: customers, orders, payments, order_items, products and categories](images/er_diagram.png)

| Table | One row is | Rows after cleaning |
|---|---|---:|
| `customers` | One registered customer | 2,000 |
| `categories` | One product category | 8 |
| `products` | One product | 120 |
| `orders` | One order | 10,000 |
| `order_items` | One product in an order | 21,110 |
| `payments` | One payment for an order | 9,800 |

See [database design](docs/03_database_design.md) for all columns, keys and rules.

## Project Structure

```text
ecommerce-sales-analysis/
├── data/raw/                  6 raw CSV files
├── docs/                      Design, cleaning rules, results and insights
├── images/                    ER diagram and result screenshots
├── scripts/
│   ├── generate_data.py       Creates the CSV files
│   └── setup_database.py      Runs all SQL scripts and reads their checks
├── sql/
│   ├── 00 to 02               Create the database and tables
│   ├── 03 to 05               Load and inspect the raw data
│   ├── 06 to 09               Clean, store and check the data
│   ├── 10 to 15               Answer and check the 15 questions
│   └── 16 to 19               Views, procedure, index test and final checks
├── tests/                     Tests for the two Python scripts
├── .github/workflows/ci.yml   Automatic checks on GitHub
├── setup.bat, setup.sh        Start the setup on Windows, or on Linux and macOS
├── pyproject.toml             Settings for ruff and pytest
├── requirements-dev.txt       Tools for development
├── LICENSE
├── CLAUDE.md                  Rules for the AI assistant used in this project
└── README.md
```

## Requirements

- MySQL Server 8.0 (tested with 8.0.46)
- MySQL Workbench 8.0, to run the queries and see the results
- A MySQL user who can create databases and change `local_infile`
- Python 3.9 or newer, for the one-command setup and the data generator

No Python packages are needed to use the project.

## Installation

1. Download this repository with the **Code** button on GitHub, or clone it with git.
2. Install MySQL Server and MySQL Workbench if you do not have them. The [setup guide](docs/02_environment_setup.md) can help.
3. Open Workbench and connect to your local MySQL server.

The CSV files are already included. To create them again, run this from the project folder:

```bash
python scripts/generate_data.py
```

This replaces the files in `data/raw/`.

## Configuration

The project has no `.env` file and stores no passwords. You enter your MySQL password only in Workbench.

The one-command setup needs no configuration. If you run the scripts by hand in Workbench, set two things before you load the data:

1. **File path.** Copy `sql/03_load_staging_data.sql` into a new folder named `sql/local/`. In your copy, replace every `C:/path/to/` with the location of your project folder. Use forward slashes. Git ignores `sql/local/`, so your path stays private.

2. **Permission to load local files.** Run this in Workbench:

   ```sql
   SET GLOBAL local_infile = 1;
   ```

   Then edit your Workbench connection, open the **Advanced** tab, add `OPT_LOCAL_INFILE=1` to the **Others** box and reconnect.

After loading the data, switch the setting off again:

```sql
SET GLOBAL local_infile = 0;
```

## How to Run

### Option 1: one command

Run this from the project folder.

Windows:

```bat
setup.bat
```

Linux or macOS:

```bash
bash setup.sh
```

It asks for your MySQL password and does not save it. Then it runs all 20 scripts, reads the 215 checks and stops at the first problem.

It never changes an existing database. If `ecommerce_sales` is already there, build a second copy under another name:

```bat
setup.bat --database ecommerce_copy
```

Use `--help` to see the options for the server, port and user.

### Option 2: step by step in Workbench

Open each script with **File > Open SQL Script** and press **Ctrl+Shift+Enter**. Run them in this order on a new database.

| Step | Scripts | What happens |
|---:|---|---|
| 1 | `00`, `01`, `02` | Creates the database and tables. |
| 2 | Your copy of `03` | Loads the CSV files. |
| 3 | `04`, `05` | Checks the load and lists the data problems. |
| 4 | `06`, `07`, `08`, `09` | Cleans the data, fills the final tables and checks them. |
| 5 | `10` to `15` | Answers the questions and checks the answers. |
| 6 | `16`, `17` | Creates the views and the procedure. |
| 7 | `18` | Tests the index. **Run one part at a time, from A to E.** |
| 8 | `19` | Runs the final checks. Every check should show PASS. |

Good to know:

- Run scripts `01` and `06` only once.
- Script `04` expects empty final tables, so run it before script `08`.
- If script `08` fails, run `ROLLBACK;` in the same tab.

If the CSV files do not load, see [troubleshooting](docs/04_data_loading.md#7-troubleshooting).

## Usage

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

| No. | Question | Script |
|---:|---|---|
| 1 | Total revenue, orders and purchasing customers | [10](sql/10_basic_analysis.sql) |
| 2 | Revenue by category | [10](sql/10_basic_analysis.sql) |
| 3 | Top 10 products by revenue | [10](sql/10_basic_analysis.sql) |
| 4 | Revenue by city | [10](sql/10_basic_analysis.sql) |
| 5 | Orders and revenue by payment method | [10](sql/10_basic_analysis.sql) |
| 6 | Monthly revenue and order count | [11](sql/11_intermediate_analysis.sql) |
| 7 | Average order value, overall and by month | [11](sql/11_intermediate_analysis.sql) |
| 8 | Cancellation and return rate | [11](sql/11_intermediate_analysis.sql) |
| 9 | Products that were never sold | [11](sql/11_intermediate_analysis.sql) |
| 10 | Customers who spend more than average | [11](sql/11_intermediate_analysis.sql) |
| 11 | Month-over-month revenue growth | [13](sql/13_advanced_sales_analysis.sql) |
| 12 | Top 3 products in each category | [13](sql/13_advanced_sales_analysis.sql) |
| 13 | Repeat customers and their share of revenue | [14](sql/14_customer_analysis.sql) |
| 14 | Cumulative revenue by month | [13](sql/13_advanced_sales_analysis.sql) |
| 15 | Customer segments | [14](sql/14_customer_analysis.sql) |

The answers are in [results for questions 1 to 10](docs/06_analysis_results.md) and [results for questions 11 to 15](docs/07_advanced_analysis_results.md).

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

Values that could not be known, such as a missing city, are stored as `Unknown`. See [data cleaning](docs/05_data_cleaning.md) for every rule.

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

See [insights and recommendations](docs/09_insights_and_recommendations.md) for what the store could do next.

## Screenshots

**Monthly growth:** revenue for all 24 months, compared with the previous month and the same month last year.

![Query result with monthly revenue, month-over-month growth and year-over-year growth for 24 months](images/result_monthly_growth.png)

**Top products:** the 3 best products by revenue in each category. The name cut off in the image is `Non-Stick Cookware Set, 5 Pieces`.

![Query result with the top 3 products by revenue in each of the 8 categories](images/result_top_products.png)

**Sales report:** the procedure call for November 2025 and its summary.

![Call of sp_sales_report for November 2025 and its summary with orders, customers, units and revenue](images/result_sales_report_procedure.png)

**Index in use:** MySQL reads 576 rows through the index. This is a later run, so its times differ slightly from the [recorded test](docs/08_reuse_and_performance.md#3-index-test).

![EXPLAIN ANALYZE text that shows an index range scan reading 576 rows from orders](images/result_index_explain.png)

## Limitations

- The data is synthetic. Some patterns were built in, such as higher sales in October and November and more returns for Fashion.
- There are no product costs, so profit cannot be measured.
- December 2025 looks lower than it should, because some late orders were not delivered yet.
- The 40 rejected order lines lower revenue by INR 129,617.15.
- The segment rules are a choice. Other rules would move customers between groups.
- The verification scripts contain expected values for this dataset. If you change the generator settings, update them too.

## Documentation

| Document | What is in it |
|---|---|
| [Project definition](docs/01_project_definition.md) | Questions, scope and formulas |
| [Environment setup](docs/02_environment_setup.md) | MySQL setup and common errors |
| [Database design](docs/03_database_design.md) | Tables, keys and rules |
| [Data loading](docs/04_data_loading.md) | Data generation and CSV import |
| [Data cleaning](docs/05_data_cleaning.md) | Problems, fixes and examples |
| [Analysis results](docs/06_analysis_results.md) | Questions 1 to 10 |
| [Advanced analysis results](docs/07_advanced_analysis_results.md) | Questions 11 to 15 |
| [Reuse and performance](docs/08_reuse_and_performance.md) | Views, procedure and index test |
| [Insights and recommendations](docs/09_insights_and_recommendations.md) | Findings and suggested actions |

## Tests

Install the tools and run the same Python checks as GitHub:

```bash
python -m pip install -r requirements-dev.txt
ruff check .
python -m pytest
```

The tests prove that the generator still creates exactly the same CSV files and that the setup notices failed or missing checks.

On GitHub, a second job builds the whole database on a new MySQL 8.0 server. It fails if any SQL check fails. It also removes one row from the data on purpose, to prove that wrong data is refused.

## Contributing

1. Fork the repository.
2. Create a branch for your change.
3. Make the change and run the tests. If you changed the SQL, build a copy of the database too.
4. Commit your work with a short, clear message.
5. Open a pull request and explain what you changed.

Please do not commit passwords or personal file paths.

## License

This project uses the [MIT License](LICENSE).

## Author

**Tanmay Singh** | [GitHub](https://github.com/TanmaySingh2711) | [LinkedIn](https://www.linkedin.com/in/tanmaysingh2711/)
