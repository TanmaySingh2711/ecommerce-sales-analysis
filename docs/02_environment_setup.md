# Environment Setup

This guide explains how the MySQL environment for this project is set up. The company in this project is fictional.

## Versions

| Tool | Version |
|---|---|
| MySQL Server (Community) | 8.0.46 |
| MySQL Workbench | 8.0 CE |

## Setup steps

1. Install MySQL Server 8.0 and MySQL Workbench 8.0 from the [official MySQL site](https://dev.mysql.com/downloads/installer/). Skip this step if both are already installed.
2. Check that the MySQL service is running. In this setup it is named `MySQL80`, uses port `3306` and starts with Windows.
3. Open Workbench and connect to the local instance. Enter the password only in Workbench and never save it in a project file.
4. Run `SELECT VERSION();` to confirm that the connection works.
5. Create the project database as described below.

## Create the database

1. In Workbench, choose **File > Open SQL Script** and open `sql/00_create_database.sql`.
2. Run the whole script with the first lightning bolt icon or **Ctrl+Shift+Enter**.
3. Open the **Schemas** tab and click refresh. `ecommerce_sales` should be listed.

Expected result:

| current_database | character_set | collation_name | mysql_version |
|---|---|---|---|
| ecommerce_sales | utf8mb4 | utf8mb4_0900_ai_ci | 8.0.46 |

The version will match the installed server. The script is safe to run again because it creates the database only if it does not exist. It does not change the settings of an existing database.

## Folder structure

```text
ecommerce-sales-analysis/
├── .claude/
│   └── settings.json
├── data/
│   ├── cleaned/
│   │   └── .gitkeep
│   └── raw/
│       └── .gitkeep
├── docs/
│   ├── 01_project_definition.md
│   └── 02_environment_setup.md
├── images/
│   └── .gitkeep
├── sql/
│   └── 00_create_database.sql
├── .gitignore
├── CLAUDE.md
└── README.md
```

Git does not track empty folders, so a small `.gitkeep` file keeps them in the repository.

## Troubleshooting

| Problem | Likely cause | What to try |
|---|---|---|
| Service not running | MySQL stopped or did not start with Windows | Open **Services** in Windows, find `MySQL80` and choose **Start** |
| Access denied | Wrong username or password | Check the username in the Workbench connection and re-enter the password |
| Port 3306 in use | Another program or MySQL server is using the port | Run `Get-NetTCPConnection -LocalPort 3306` in PowerShell to find the process ID. If it belongs to `MySQL80`, this is normal |
| Workbench cannot connect | Service stopped, or wrong host or port | Check that the service is running and that the connection uses `localhost` and port `3306` |
