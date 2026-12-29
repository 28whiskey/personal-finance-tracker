A friendly little money tracker for your terminal. Built with Bash and PostgreSQL, it helps you record income and expenses, keep account balances up to date, and see everything in one place.

I made this project because tracking money should not feel like decoding a spreadsheet. The app gives you a simple menu, while PostgreSQL takes care of the careful database work behind the scenes.

What it can do
Add bank or cash accounts for one or more account holders.
Record income and expenses with a category, description, and payment method.
See all transactions with money in and money out clearly separated.
View the balance after every transaction, plus current account balances.
Filter transactions by holder using a holder ID, an exact name, or a unique partial name.
Delete a transaction and automatically reverse its effect on the account balance.
Delete a holder only after typing their full name for confirmation.
Record a new account’s starting balance as an Opening Balance income transaction.
Quick start
You will need
Bash
PostgreSQL and psql
Access to the PostgreSQL postgres role, or a connection configured in the script
Set it up
Keep these two files in the same folder:


finance_improved.sh

finance_improved.sql
Create the database if it does not already exist:

Bash

sudo -u postgres createdb finance
If you already have data you care about, make a backup first:

Bash

sudo -u postgres pg_dump finance > finance_backup.sql
Make the script executable and start it:

Bash

chmod +x finance_improved.sh
./finance_improved.sh
The script checks the database schema when it starts. If an older schema is found, it applies 
finance_improved.sql
 automatically. You can also apply the migration yourself:

Bash

sudo -u postgres psql -d finance -v ON_ERROR_STOP=1 -f finance_improved.sql
Using the menu
Option	What you can do
1. Add Accounts	Create an account and choose its holder and starting balance.
2. View Accounts	See account IDs, holders, bank names, currencies, and balances.
3. Add Transactions	Record money coming in or money going out.
4. View Transactions	See every transaction with separate money-in and money-out columns.
5. View Transactions by Holder	See one person’s transactions and net balance.
6. View Balance	See the running balance after each transaction and current balances.
7. Delete Transaction	Delete a transaction and reverse its balance effect.
8. Delete Holder	Remove a holder, their accounts, and their transactions after confirmation.
9. Exit	Leave the program.
After each action, you return to the menu. Choose 9 when you are finished.

A few helpful details
If two holders have similar names, use the holder ID instead of guessing from the name.
A starting balance greater than zero is saved as an Opening Balance transaction, so it appears in the transaction history and running balance.
Holder deletion asks for the full holder name before anything is removed.


Built with
Bash · PostgreSQL · SQL · Linux/WSL

This is a personal finance learning project, not a replacement for a bank or professional accounting software. Be kind to your data: back up first, and double-check before deleting anything.