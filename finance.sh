#!/bin/bash
# ============================================================
#  Personal Finance Tracker (improved rewrite)
#  PostgreSQL + Bash
#
#  Fixes are tagged [FIX #n]:
#   #1  SQL injection / apostrophe breakage -> sql_escape()
#   #2  silent failures                    -> set -euo pipefail + ON_ERROR_STOP
#   #3  hard-coded "sudo -u postgres"      -> configurable PSQL command
#   #4  no input validation                -> type / amount / account checks
#   #5  insert + balance update not atomic -> one BEGIN...COMMIT block
#   #6  balance mixes currencies / NULL    -> per-currency COALESCE query
#   #7  read without -r, unquoted vars     -> read -r, "$var", "$choice"
#   #8  schema typos / wrong table order   -> see finance_improved.sql
#   #9  IN and OUT are obvious             -> separate money_in/money_out columns
#   #10 balance after EVERY transaction    -> running total (window function)
#   #11 account holders                    -> holders table + holder_id
#   #12 delete a transaction               -> reverses its balance effect
#   #13 delete a holder                    -> removes accounts + transactions + holder
#   #14 filter transactions by holder      -> ID, exact name, or unique partial name
#   #15 holder deletion needs the FULL name typed to confirm
#   #16 opening balance                    -> recorded as an IN transaction
#   #17 ambiguous holder names             -> require holder_id instead of guessing
# ============================================================

set -euo pipefail     # [FIX #2] stop on the first error; unset variables are errors

# -------------------------- configuration ---------------------------
# [FIX #3] Change the database connection in this one place if needed.
DB="${DB:-finance}"
PSQL=(sudo -u postgres psql -d "$DB" -v ON_ERROR_STOP=1)

# -------------------------- schema compatibility ---------------------
# The script uses holders.holder_id and accounts.bank_name. If an older
# database does not have them, apply the safe, non-destructive SQL migration
# once. The SQL file is kept beside this script.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SQL_FILE="${SQL_FILE:-$SCRIPT_DIR/finance_improved.sql}"

schema_is_ready() {
    "${PSQL[@]}" -t -A -c "SELECT CASE WHEN
        to_regclass('holders') IS NOT NULL
        AND to_regclass('transactions') IS NOT NULL
        AND EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = current_schema()
              AND table_name = 'accounts'
              AND column_name = 'holder_id'
        )
        AND EXISTS (
            SELECT 1 FROM information_schema.columns
            WHERE table_schema = current_schema()
              AND table_name = 'accounts'
              AND column_name = 'bank_name'
        )
        THEN 1 ELSE 0 END;"
}

ensure_schema() {
    local ready
    if ! ready=$(schema_is_ready); then
        echo " [!!] Could not check the database schema."
        return 1
    fi
    if [ "$ready" = "1" ]; then
        return 0
    fi

    echo "  Database schema needs an update; applying $SQL_FILE..."
    if [ ! -f "$SQL_FILE" ]; then
        echo " [!!] Missing schema file: $SQL_FILE"
        return 1
    fi
    if ! "${PSQL[@]}" -f "$SQL_FILE"; then
        echo " [!!] Could not apply $SQL_FILE."
        return 1
    fi
    return 0
}

schema_ok=1
if ! ensure_schema; then
    schema_ok=0
    echo "  Apply $SQL_FILE and restart to use the other options; option 9 still exits."
fi

# ---------------------------- helpers --------------------------------

# [FIX #1] In SQL, a single quote is escaped by doubling it: ' -> ''
sql_escape() {
    printf '%s' "$1" | sed "s/'/''/g"
}

# [FIX #4] Positive number with at most two decimal places.
is_positive_amount() {
    [[ "$1" =~ ^[0-9]+(\.[0-9]{1,2})?$ ]] || return 1
    awk -v x="$1" 'BEGIN { exit !(x > 0) }'
}

# Zero is allowed only for an account's starting balance.
is_nonnegative_amount() {
    [[ "$1" =~ ^[0-9]+(\.[0-9]{1,2})?$ ]]
}

account_exists() {
    local count
    count=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM accounts WHERE id = $1") || return 1
    [ "$count" = "1" ]
}

transaction_exists() {
    local count
    count=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM transactions WHERE transaction_id = $1") || return 1
    [ "$count" = "1" ]
}

# [FIX #14/#17] Resolve a holder without guessing when names are similar.
#   * numeric input is treated as holder_id;
#   * an exact name wins (case-insensitive);
#   * otherwise a partial name is allowed only when it matches ONE holder.
# Prints the holder_id on success. Returns 1 for no match or multiple matches.
resolve_holder() {
    local input="$1"
    local esc count

    if [[ "$input" =~ ^[0-9]+$ ]]; then
        count=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM holders WHERE holder_id = $input") || return 1
        if [ "$count" = "1" ]; then
            printf '%s\n' "$input"
            return 0
        fi
        return 1
    fi

    [ -n "$input" ] || return 1
    esc=$(sql_escape "$input")

    # Exact name first, even if it is also part of another holder's name.
    count=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM holders WHERE lower(name) = lower('$esc')") || return 1
    if [ "$count" = "1" ]; then
        "${PSQL[@]}" -t -A -c "SELECT holder_id FROM holders WHERE lower(name) = lower('$esc')" || return 1
        return 0
    fi

    # No exact match: allow a partial name only when it is unambiguous.
    count=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM holders WHERE position(lower('$esc') in lower(name)) > 0") || return 1
    if [ "$count" = "1" ]; then
        "${PSQL[@]}" -t -A -c "SELECT holder_id FROM holders WHERE position(lower('$esc') in lower(name)) > 0" || return 1
        return 0
    fi

    # Zero matches = not found; more than one = ambiguous. Both need an ID.
    return 1
}

holder_name_for_id() {
    "${PSQL[@]}" -t -A -c "SELECT name FROM holders WHERE holder_id = $1"
}

confirm() {
    local answer
    read -rp "  Type 'yes' to confirm: " answer
    [ "$answer" = "yes" ]
}

# ---------------------------- main menu ------------------------------
echo "~~~ Personal Finance Tracker ~~~"

# Return to the menu after every operation; only option 9 stops the loop.
running=1
while [ "$running" -eq 1 ]; do
    echo ""
    echo "1. Add Accounts"
    echo "2. View Accounts"
    echo "3. Add Transactions"
    echo "4. View Transactions"
    echo "5. View Transactions by Holder"
    echo "6. View Balance"
    echo "7. Delete Transaction"
    echo "8. Delete Holder"
    echo "9. Exit"
    read -rp "Choose (1-9): " choice

    # If setup could not be completed, do not run queries against an old
    # schema. The user can still choose option 9 to exit cleanly.
    if [ "$schema_ok" -ne 1 ] && [ "$choice" != "9" ]; then
        echo "  Database is not ready. Apply $SQL_FILE and restart the script."
        continue
    fi

    case "$choice" in
        1)
            echo ""
            echo "~~~ Add Accounts ~~~"
            echo "  Holders on file (use holder_id when names are similar):"
            "${PSQL[@]}" -c "SELECT holder_id, name FROM holders ORDER BY holder_id;"

            # Choose an existing holder or explicitly create a new one.
            while true; do
                read -rp "Holder ID, exact/unique name, or 'new' to create one: " acc_holder_input
                if [ "$acc_holder_input" = "new" ]; then
                    while true; do
                        read -rp "New holder full name: " new_holder_name
                        if [ -n "$new_holder_name" ]; then break; fi
                        echo "  Holder name cannot be empty."
                    done
                    esc_new_holder=$(sql_escape "$new_holder_name")
                    if ! "${PSQL[@]}" -c "INSERT INTO holders (name) VALUES ('$esc_new_holder') ON CONFLICT DO NOTHING;"; then
                        echo "  Could not create the holder; try again."
                        continue
                    fi
                    acc_holder_id=$("${PSQL[@]}" -t -A -c "SELECT holder_id FROM holders WHERE lower(name) = lower('$esc_new_holder')") || {
                        echo "  Could not read the holder; try again."
                        continue
                    }
                    if [ -n "$acc_holder_id" ]; then
                        break
                    fi
                    echo "  Could not find the holder; try again."
                elif acc_holder_id=$(resolve_holder "$acc_holder_input"); then
                    break
                else
                    echo "  No unique holder match. Use a holder ID from the list, or type 'new'."
                fi
            done

            while true; do
                read -rp "Bank Name (e.g. UBA, GTBank): " acc_bank_name
                if [ -n "$acc_bank_name" ]; then break; fi
                echo "  The bank name cannot be empty."
            done
            while true; do
                read -rp "Starting Balance (e.g. 0 or 1500.50): " acc_balance
                if is_nonnegative_amount "$acc_balance"; then break; fi
                echo "  Please type a non-negative number."
            done
            read -rp "Account Type [Cash]: " acc_type
            [ -n "$acc_type" ] || acc_type="Cash"
            while true; do
                read -rp "Currency (NGN / USD): " acc_currency
                acc_currency=$(printf '%s' "$acc_currency" | tr '[:lower:]' '[:upper:]')
                if [[ "$acc_currency" =~ ^[A-Z]{3}$ ]]; then break; fi
                echo "  Please type a three-letter currency code, e.g. NGN or USD."
            done

            esc_acc_bank_name=$(sql_escape "$acc_bank_name")
            esc_acc_type=$(sql_escape "$acc_type")

            # [FIX #16] A starting balance becomes an opening IN transaction.
            # The account starts at 0; the opening row and balance update commit
            # together, so no view can lose or double-count the starting money.
            if "${PSQL[@]}" -c "
                BEGIN;
                INSERT INTO accounts (holder_id, bank_name, balance, account_type, currency)
                VALUES ($acc_holder_id, '$esc_acc_bank_name', 0, '$esc_acc_type', '$acc_currency');
                INSERT INTO transactions (transaction_type, transaction_amount, category, description, payment_method, account_id, transaction_date)
                SELECT 'income', $acc_balance, 'Opening Balance', 'Initial account balance', 'Opening Balance', id, CURRENT_DATE
                FROM accounts
                WHERE holder_id = $acc_holder_id
                  AND bank_name = '$esc_acc_bank_name'
                  AND $acc_balance > 0;
                UPDATE accounts
                SET balance = balance + $acc_balance
                WHERE holder_id = $acc_holder_id
                  AND bank_name = '$esc_acc_bank_name';
                COMMIT;"
            then
                echo "[OK] Account saved with its opening balance."
            else
                echo "[!!] Could not save — maybe that holder already has an account with that bank name."
            fi
            ;;

        2)
            echo ""
            echo "~~~ Accounts ~~~"
            "${PSQL[@]}" -c "SELECT a.id, a.holder_id, h.name AS holder_name,
                       a.bank_name AS bank_name, a.account_type, a.currency, a.balance
                FROM accounts a
                JOIN holders h ON h.holder_id = a.holder_id
                ORDER BY a.id;"
            ;;

        3)
            echo ""
            echo "~~~ Add Transactions ~~~"

            # Never treat a typo as an expense: ask until the type is valid.
            while true; do
                read -rp "Type (income / expense): " t_type
                t_type=$(printf '%s' "$t_type" | tr '[:upper:]' '[:lower:]')
                if [ "$t_type" = "income" ] || [ "$t_type" = "expense" ]; then
                    break
                fi
                echo "  Please type exactly 'income' or 'expense'."
            done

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

            echo ""
            echo "~~~ Choose Account ~~~"
            # Show holder_id as well as names so users can distinguish people.
            "${PSQL[@]}" -c "SELECT a.id, h.holder_id, h.name AS holder_name,
                       a.bank_name AS bank_name, a.balance, a.currency
                FROM accounts a
                JOIN holders h ON h.holder_id = a.holder_id
                ORDER BY a.id;"
            while true; do
                read -rp "Account ID: " account_id
                if [[ "$account_id" =~ ^[0-9]+$ ]] && account_exists "$account_id"; then
                    break
                fi
                echo "  No account with that ID — pick one from the list above."
            done

            esc_category=$(sql_escape "$category")
            esc_description=$(sql_escape "$description")
            esc_payment_method=$(sql_escape "$payment_method")

            if [ "$t_type" = "income" ]; then
                signed_amount="$amount"
            else
                signed_amount="-$amount"
            fi

            # INSERT + balance UPDATE are atomic: either both happen or neither.
            if "${PSQL[@]}" -c "
                BEGIN;
                INSERT INTO transactions (transaction_type, transaction_amount, category, description, payment_method, account_id, transaction_date)
                VALUES ('$t_type', $amount, '$esc_category', '$esc_description', '$esc_payment_method', $account_id, CURRENT_DATE);
                UPDATE accounts SET balance = balance + ($signed_amount) WHERE id = $account_id;
                COMMIT;"
            then
                echo " [OK] Transaction saved!"
            else
                echo " [!!] Could not save the transaction — nothing was changed."
            fi
            ;;

        4)
            echo ""
            echo "~~~ All Transactions ~~~"
            # [FIX #9] Separate columns make both directions unmistakable.
            # Opening-balance transactions are included as IN automatically.
            "${PSQL[@]}" -c "SELECT t.transaction_id, a.id AS account_id,
                       h.holder_id, h.name AS holder_name, a.bank_name AS bank_name,
                       t.transaction_date,
                       CASE WHEN t.transaction_type = 'income' THEN 'IN' ELSE 'OUT' END AS flow,
                       CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE 0 END AS money_in,
                       CASE WHEN t.transaction_type = 'expense' THEN t.transaction_amount ELSE 0 END AS money_out,
                       CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE -t.transaction_amount END AS signed_amount,
                       t.category, t.description, t.payment_method
                FROM transactions t
                JOIN accounts a ON a.id = t.account_id
                JOIN holders h ON h.holder_id = a.holder_id
                ORDER BY t.transaction_date DESC, t.transaction_id DESC;"
            ;;

        5)
            # [FIX #14/#17] Filter by holder_id, exact name, or unique partial name.
            echo ""
            echo "~~~ Transactions by Holder ~~~"
            echo "  Holders on file (use holder_id when names are similar):"
            "${PSQL[@]}" -c "SELECT h.holder_id, h.name, count(a.id) AS accounts
                FROM holders h
                LEFT JOIN accounts a ON a.holder_id = h.holder_id
                GROUP BY h.holder_id, h.name
                ORDER BY h.holder_id;"
            while true; do
                read -rp "Holder ID or name (0 to cancel): " v_holder_input
                if [ "$v_holder_input" = "0" ]; then
                    echo "  Cancelled."
                    break
                fi
                if v_holder_id=$(resolve_holder "$v_holder_input"); then
                    echo ""
                    "${PSQL[@]}" -c "SELECT h.holder_id, h.name AS holder_name
                        FROM holders h WHERE h.holder_id = $v_holder_id;"
                    "${PSQL[@]}" -c "SELECT t.transaction_id, a.bank_name AS bank_name,
                               t.transaction_date,
                               CASE WHEN t.transaction_type = 'income' THEN 'IN' ELSE 'OUT' END AS flow,
                               CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE 0 END AS money_in,
                               CASE WHEN t.transaction_type = 'expense' THEN t.transaction_amount ELSE 0 END AS money_out,
                               CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE -t.transaction_amount END AS signed_amount,
                               t.category, t.description, t.payment_method
                        FROM transactions t
                        JOIN accounts a ON a.id = t.account_id
                        WHERE a.holder_id = $v_holder_id
                        ORDER BY t.transaction_date DESC, t.transaction_id DESC;"
                    "${PSQL[@]}" -c "SELECT COALESCE(SUM(CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE -t.transaction_amount END), 0) AS holder_net_balance
                        FROM transactions t
                        JOIN accounts a ON a.id = t.account_id
                        WHERE a.holder_id = $v_holder_id;"
                    break
                fi
                echo "  No unique holder match. Use a holder ID from the list, or a unique name."
            done
            ;;

        6)
            echo ""
            echo "~~~ Your Balance ~~~"
            # [FIX #10] money_out is always present; balance_after is calculated
            # after every IN and OUT row. Opening balance is an IN row, so the
            # final running balance includes the account's starting money.
            "${PSQL[@]}" -c "SELECT a.id AS account_id, h.holder_id,
                       h.name AS holder_name, a.bank_name AS bank_name, t.transaction_date,
                       CASE WHEN t.transaction_type = 'income' THEN 'IN' ELSE 'OUT' END AS flow,
                       CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE 0 END AS money_in,
                       CASE WHEN t.transaction_type = 'expense' THEN t.transaction_amount ELSE 0 END AS money_out,
                       CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE -t.transaction_amount END AS signed_amount,
                       SUM(CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE -t.transaction_amount END)
                           OVER (PARTITION BY t.account_id
                                 ORDER BY t.transaction_date, t.transaction_id
                                 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS balance_after
                FROM transactions t
                JOIN accounts a ON a.id = t.account_id
                JOIN holders h ON h.holder_id = a.holder_id
                ORDER BY a.id, t.transaction_date, t.transaction_id;"
            echo "  Current account balances:"
            "${PSQL[@]}" -c "SELECT a.id AS account_id, h.holder_id,
                       h.name AS holder_name, a.bank_name AS bank_name,
                       a.currency, a.balance AS current_balance
                FROM accounts a
                JOIN holders h ON h.holder_id = a.holder_id
                ORDER BY a.id;"
            ;;

        7)
            # [FIX #12] Delete one transaction and reverse its balance effect.
            echo ""
            echo "~~~ Delete Transaction ~~~"
            "${PSQL[@]}" -c "SELECT t.transaction_id, a.bank_name AS bank_name, t.transaction_date,
                       CASE WHEN t.transaction_type = 'income' THEN 'IN' ELSE 'OUT' END AS flow,
                       CASE WHEN t.transaction_type = 'income' THEN t.transaction_amount ELSE 0 END AS money_in,
                       CASE WHEN t.transaction_type = 'expense' THEN t.transaction_amount ELSE 0 END AS money_out,
                       t.category
                FROM transactions t
                JOIN accounts a ON a.id = t.account_id
                ORDER BY t.transaction_date DESC, t.transaction_id DESC;"
            while true; do
                read -rp "Transaction ID to delete (0 to cancel): " del_id
                if [ "$del_id" = "0" ]; then
                    echo "  Cancelled."
                    break
                fi
                if [[ "$del_id" =~ ^[0-9]+$ ]] && transaction_exists "$del_id"; then
                    txn_info=$("${PSQL[@]}" -t -A -F'|' -c "SELECT account_id, CASE WHEN transaction_type = 'income' THEN transaction_amount ELSE -transaction_amount END FROM transactions WHERE transaction_id = $del_id")
                    t_account="${txn_info%%|*}"
                    t_signed="${txn_info##*|}"
                    echo "  Deleting this also reverses its effect on account #$t_account's balance."
                    if confirm; then
                        if "${PSQL[@]}" -c "
                            BEGIN;
                            UPDATE accounts SET balance = balance - ($t_signed) WHERE id = $t_account;
                            DELETE FROM transactions WHERE transaction_id = $del_id;
                            COMMIT;"
                        then
                            echo " [OK] Transaction $del_id deleted."
                        else
                            echo " [!!] Could not delete the transaction — nothing was changed."
                        fi
                    else
                        echo "  Cancelled — nothing was deleted."
                    fi
                    break
                fi
                echo "  No transaction with that ID."
            done
            ;;

        8)
            # [FIX #13/#15/#17] Delete by holder_id or exact full name. A partial
            # name is never enough for deletion; confirmation also requires the
            # full canonical holder name.
            echo ""
            echo "~~~ Delete Holder ~~~"
            echo "  Holders on file (use holder_id when names are similar):"
            "${PSQL[@]}" -c "SELECT h.holder_id, h.name, count(a.id) AS accounts
                FROM holders h
                LEFT JOIN accounts a ON a.holder_id = h.holder_id
                GROUP BY h.holder_id, h.name
                ORDER BY h.holder_id;"
            while true; do
                read -rp "Holder ID or FULL name to delete (0 to cancel): " del_holder_input
                if [ "$del_holder_input" = "0" ]; then
                    echo "  Cancelled."
                    break
                fi

                if [[ "$del_holder_input" =~ ^[0-9]+$ ]]; then
                    del_holder_id="$del_holder_input"
                    if ! del_holder_name=$(holder_name_for_id "$del_holder_id"); then
                        echo "  Could not read that holder; try again."
                        continue
                    fi
                    if [ -z "$del_holder_name" ]; then
                        echo "  No holder with that ID."
                        continue
                    fi
                else
                    esc_del_input=$(sql_escape "$del_holder_input")
                    del_holder_id=$("${PSQL[@]}" -t -A -c "SELECT holder_id FROM holders WHERE lower(name) = lower('$esc_del_input')") || {
                        echo "  Could not search for that holder; try again."
                        continue
                    }
                    if [[ ! "$del_holder_id" =~ ^[0-9]+$ ]]; then
                        echo "  No exact full-name match. Use the holder ID instead."
                        continue
                    fi
                    if ! del_holder_name=$(holder_name_for_id "$del_holder_id"); then
                        echo "  Could not read that holder; try again."
                        continue
                    fi
                fi

                h_accounts=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM accounts WHERE holder_id = $del_holder_id") || {
                    echo "  Could not count accounts; nothing was deleted."
                    continue
                }
                h_txns=$("${PSQL[@]}" -t -A -c "SELECT count(*) FROM transactions t JOIN accounts a ON a.id = t.account_id WHERE a.holder_id = $del_holder_id") || {
                    echo "  Could not count transactions; nothing was deleted."
                    continue
                }
                echo "  WARNING: this permanently deletes $h_accounts account(s) and $h_txns transaction(s) for '$del_holder_name' (holder_id $del_holder_id)."
                read -rp "  Type the FULL holder name to confirm: " confirm_name
                if [ "$confirm_name" = "$del_holder_name" ]; then
                    if "${PSQL[@]}" -c "
                        BEGIN;
                        DELETE FROM transactions WHERE account_id IN (SELECT id FROM accounts WHERE holder_id = $del_holder_id);
                        DELETE FROM accounts WHERE holder_id = $del_holder_id;
                        DELETE FROM holders WHERE holder_id = $del_holder_id;
                        COMMIT;"
                    then
                        echo " [OK] Holder '$del_holder_name' (ID $del_holder_id) deleted."
                    else
                        echo " [!!] Could not delete the holder — nothing was changed."
                    fi
                else
                    echo "  Name does not match — cancelled. Nothing was deleted."
                fi
                break
            done
            ;;

        9)
            echo "Thank you for choosing us !"
            running=0
            ;;

        *)
            echo "Invalid choice, try again."
            ;;
    esac
done
