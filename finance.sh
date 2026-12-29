#!/bin/bash
# ============================================================
#  Personal Finance Tracker (improved rewrite)
#  PostgreSQL + Bash
#
#  Same menu and same ideas as the original — but every bug is
#  fixed, and each fix is tagged  [FIX #n]  so you can find it:
#
#   #1  SQL injection / apostrophe breakage -> sql_escape()
#   #2  silent failures                    -> set -euo pipefail + ON_ERROR_STOP
#   #3  hard-coded "sudo -u postgres"      -> configurable PSQL command
#   #4  no input validation                -> type / amount / account checks
#   #5  insert + balance update not atomic -> one BEGIN...COMMIT block
#   #6  balance mixes currencies / NULL    -> per-currency COALESCE query
#   #7  read without -r, unquoted vars     -> read -r, "$var", "$choice"
#   #8  schema typos / wrong table order   -> see finance_improved.sql
# ============================================================

set -euo pipefail     # [FIX #2] stop on the first error; unset variables are errors

# -------------------------- configuration ---------------------------
# [FIX #3] The original hard-coded "sudo -u postgres" everywhere.
#          Now it is ONE place you can change.
#          Better long-term setup: create your own Postgres role and
#          connect as yourself instead of the superuser, e.g.:
#              PSQL=(psql -U "$USER" -d "$DB" -v ON_ERROR_STOP=1)
DB="${DB:-finance}"
PSQL=(sudo -u postgres psql -d "$DB" -v ON_ERROR_STOP=1)

# ---------------------------- helpers --------------------------------

# [FIX #1] Make text safe to paste between single quotes in SQL.
#          In SQL, a single quote is escaped by doubling it:  '  ->  ''
#          So  McDonald's  becomes  McDonald''s  and cannot break out
#          of the string (this is what stops SQL injection).
sql_escape() {
    printf '%s' "$1" | sed "s/'/''/g"
}

# [FIX #4] Is this a positive number with up to 2 decimals?
#          The regex runs first, so awk only ever sees a safe number.
is_positive_amount() {
    [[ "$1" =~ ^[0-9]+(\.[0-9]{1,2})?$ ]] || return 1
    awk -v x="$1" 'BEGIN { exit !(x > 0) }'
}

# [FIX #4] Does this account id exist? Success/failure only, no output.
account_exists() {
    local count
    count=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM accounts WHERE id = $1")
    [ "$count" -eq 1 ]
}

# ---------------------------- main menu ------------------------------
echo "~~~ Personal Finance Tracker ~~~"

while true; do
    echo ""
    echo "1. Add Transaction"
    echo "2. View Transactions"
    echo "3. View Balance"
    echo "4. View Accounts"
    echo "5. Add Account"
    echo "6. Exit"
    read -rp "Choose (1-6): " choice          # [FIX #7] -r keeps backslashes intact

    case "$choice" in                          # [FIX #7] quoted "$choice"
        1)
            echo ""
            echo "~~~ Add Transaction ~~~"

            # ---- type: must be exactly income or expense ----
            # The original treated EVERYTHING that wasn't "income" as an
            # expense, so a typo like "icome" silently moved your money
            # in the wrong direction. Ask until it is right.
            while true; do
                read -rp "Type (income / expense): " t_type
                t_type=$(printf '%s' "$t_type" | tr '[:upper:]' '[:lower:]')  # [FIX #7]
                if [ "$t_type" = "income" ] || [ "$t_type" = "expense" ]; then
                    break
                fi
                echo "  Please type exactly 'income' or 'expense'."
            done

            # ---- amount: must be a positive number ----
            while true; do
                read -rp "Amount (e.g. 1500 or 99.50): " amount
                if is_positive_amount "$amount"; then
                    break
                fi
                echo "  Please type a positive number, e.g. 1500 or 99.50."
            done

            read -rp "Category (e.g. Salary, Groceries): " category
            read -rp "Description: " description
            read -rp "Payment Method (Cash / Transfer / Card): " payment_method

            # ---- account: must exist ----
            echo ""
            echo "~~~ Choose Account ~~~"
            "${PSQL[@]}" -c "SELECT id, name, balance, currency FROM accounts ORDER BY id;"
            while true; do
                read -rp "Account ID: " account_id
                if [[ "$account_id" =~ ^[0-9]+$ ]] && account_exists "$account_id"; then
                    break
                fi
                echo "  No account with that ID — pick one from the list above."
            done

            # [FIX #1] escape everything the user typed.
            # t_type, amount and account_id are NOT escaped because they
            # were validated above (two fixed words / a number / an id).
            esc_category=$(sql_escape "$category")
            esc_description=$(sql_escape "$description")
            esc_payment_method=$(sql_escape "$payment_method")

            # Work out the sign ONCE, in one place.
            if [ "$t_type" = "income" ]; then
                signed_amount="$amount"
            else
                signed_amount="-$amount"
            fi

            # [FIX #5] INSERT + UPDATE in ONE database transaction:
            # either both happen, or neither does. In the original these
            # were two separate psql calls — a crash (or Ctrl+C) between
            # them left the books permanently wrong.
            if "${PSQL[@]}" -c "
                BEGIN;
                INSERT INTO transactions (transaction_type, transaction_amount, category, description, payment_method, account_id, transaction_date)
                VALUES ('$t_type', $amount, '$esc_category', '$esc_description', '$esc_payment_method', $account_id, CURRENT_DATE);
                UPDATE accounts SET balance = balance + ($signed_amount) WHERE id = $account_id;
                COMMIT;"
            then
                echo " [OK] Transaction saved!"
            else
                # [FIX #2] with ON_ERROR_STOP the database told us it failed,
                # so we say so — the original printed "[OK]" even on failure.
                echo " [!!] Could not save the transaction — nothing was changed."
            fi
            ;;

        2)
            echo ""
            echo "~~~ All Transactions ~~~"
            # newest first — what you want in a finance app
            "${PSQL[@]}" -c "SELECT transaction_id, transaction_type, category, transaction_amount, transaction_date, description, payment_method, account_id
                FROM transactions
                ORDER BY transaction_date DESC, transaction_id DESC;"
            ;;
        3)
            echo ""
            echo "~~~ Your Balance ~~~"
            # [FIX #6] Per account, grouped by currency, never NULL.
            # The original summed NGN and USD together (meaningless) and
            # printed an empty balance when there were no transactions.
            "${PSQL[@]}" -c "SELECT a.name AS account, a.currency AS currency,
                       COALESCE(SUM(CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE -t.transaction_amount END), 0) AS balance
                FROM accounts a
                LEFT JOIN transactions t ON t.account_id = a.id
                GROUP BY a.id, a.name, a.currency
                ORDER BY a.id;"
            ;;
        4)
            echo ""
            echo "~~~ Accounts ~~~"
            "${PSQL[@]}" -c "SELECT id, name, balance, account_type, currency FROM accounts
                ORDER BY id;"
            ;;
        5)
            echo ""
            echo "~~~ Add Account ~~~"
            while true; do
                read -rp "Account Name (e.g. Bank, Cash): " acc_name
                if [ -n "$acc_name" ]; then break; fi
                echo "  The name cannot be empty."
            done
            while true; do
                read -rp "Balance (e.g. 0 or 1500.50): " acc_balance
                if [[ "$acc_balance" =~ ^[0-9]+(\.[0-9]{1,2})?$ ]]; then break; fi
                echo "  Please type a non-negative number."
            done
            read -rp "Account Type (Cash / Bank / Savings): " acc_type
            read -rp "Currency (NGN / USD): " acc_currency

            # [FIX #1] + [FIX #2]: escaped input, and honest success/failure.
            if "${PSQL[@]}" -c "INSERT INTO accounts (name, balance, account_type, currency)
                    VALUES ('$(sql_escape "$acc_name")', $acc_balance, '$(sql_escape "$acc_type")', '$(sql_escape "$acc_currency")');"
            then
                echo "[OK] Account saved !"
            else
                echo "[!!] Could not save — maybe an account with that name already exists."
            fi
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
