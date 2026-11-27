# Personal Finance Tracker
Bash + PostgreSQL
A simple app I built to keep track of my money using only the terminal and PostgreSQL.
No Excel spreadsheets and no fancy apps lol.
This was made with the personal intention to enforce financial discipline henceforth.
I decided to share with whoever is interested.
P.S Read "The Richest Man in Babylon".
This app lets the user add accounts, log income and expenses and watch the balance change.

## What it can do
- Create accounts: Cash, Bank, Savings.
- Add transactions: Income or Expense with a category and a note.
- View all your transactions in one place
- Update an account when your balance changes

## What I used
- Bash for the menu and interface
- PostgreSQL to store data safely
- WSL where it was built and tested

## How to run it
1. Create database:
    sudo -u postgres createdb finance
2. Create tables:
    sudo -u postgres psql -d finance -f finance.sql
3. Run
    ./finance.sh

This is my first Bash + SQL project so it could use some improvements, feel free to send me some ideas
and fork it so as to make it better.
If you try it, don't hesitate to share what you think.