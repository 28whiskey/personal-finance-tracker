#!/bin/bash
# Personal Finance Tracker
# PostgreSQL + Bash
# Database: finance

DB="finance"

echo "~~~ Personal Finance Tracker ~~~"

while true; do
    echo ""
    echo "1. Add Transaction"
    echo "2. View Transactions"
    echo "3. View Balance"
    echo "4. View Accounts"
    echo "5. Add Account"
    echo "6. Exit"
    echo -n "Choose (1-6): "
    read choice

    case $choice in
        1)
            echo ""
            echo "~~~ Add Transaction ~~~"
            echo -n "Type (income / expense): "
            read t_type
            t_type=$(echo "$t_type" | tr 'A-Z' 'a-z')
            echo -n "Category (e.g Salary, Groceries): "
            read category
            echo -n "Amount: "
            read amount
            echo -n "Description: "
            read description
            echo -n "Payment Method (Cash / Transfer / Card): "
            read payment_method
            echo ""
            echo "~~~ Choose Account ~~~"
            sudo -u postgres psql -d $DB -c "SELECT id, name, balance FROM accounts ORDER BY id;"
            echo -n "Account ID: "
            read account_id
            sudo -u postgres psql -d $DB -c "INSERT INTO transactions (transaction_type, transaction_amount, category, description, payment_method, account_id, transaction_date) VALUES ('$t_type', $amount, '$category', '$description', '$payment_method', '$account_id', CURRENT_DATE);"
            if [ "$t_type" = "income" ]; then
                sudo -u postgres psql -d $DB -c "UPDATE accounts SET balance = balance + $amount WHERE id = $account_id;"
            else
                sudo -u postgres psql -d $DB -c "UPDATE accounts SET balance = balance - $amount WHERE id = $account_id;"
            fi
            echo " [OK] Transaction saved!"
            ;;
        
        2)
            echo ""
            echo "~~~ All Transactions ~~~"
            sudo -u postgres psql -d $DB -c "SELECT transaction_id, transaction_type, category, transaction_amount, transaction_date, description, payment_method, account_id FROM transactions
                ORDER BY transaction_id;"
            ;;
        3)
            echo ""
            echo "~~~ Your Balance ~~~"
            sudo -u postgres psql -d $DB -c "SELECT SUM(CASE WHEN LOWER(transaction_type)='income' THEN transaction_amount ELSE -transaction_amount END)
                AS balance FROM transactions;"
            ;;
        4)
            echo ""
            echo "~~~ Accounts ~~~"
            sudo -u postgres psql -d $DB -c "SELECT id, name, balance, account_type, currency FROM accounts
                ORDER BY id;"
            ;;
        5)
            echo ""
            echo "~~~ Add Account ~~~"
            echo -n "Account Name (e.g. Bank, Cash):"
            read acc_name
            echo -n "Balance: "
            read acc_balance
            echo -n "Account Type (Cash / Bank / Savings): "
            read acc_type
            echo -n "Currency (NGN / USD): "
            read acc_currency
            sudo -u postgres psql -d $DB -c "INSERT INTO accounts (name, balance, account_type, currency)
                VALUES ('$acc_name', $acc_balance, '$acc_type', '$acc_currency');"
            echo "[OK] Account saved !"
            ;;
        6)
            echo "Thank you for choosing us !"
            break
            ;;
        *)
            echo "Invalid choice, try again."
            ;;
    esac
done
