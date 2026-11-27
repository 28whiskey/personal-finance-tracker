# Personal Finance Tracker
Bash + PostgreSQL

## Setup
1. Create database:
    sudo -u postgres createdb finance
2. Create tables:
    sudo -u postgres psql -d finance -f finance.sql
3. Run
    ./finance.sh