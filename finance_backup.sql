--
-- PostgreSQL database dump
--

\restrict aVBROutEowkOzCKP9p3gZ44gRBakMhHgkFjHCQ5J6uv68thpIOSJg2vMp10GYj9

-- Dumped from database version 18.6 (Ubuntu 18.6-0ubuntu0.26.04.1)
-- Dumped by pg_dump version 18.6 (Ubuntu 18.6-0ubuntu0.26.04.1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: accounts; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.accounts (
    id integer NOT NULL,
    bank_name character varying(50) CONSTRAINT accounts_name_not_null NOT NULL,
    balance numeric(10,2) DEFAULT 0,
    account_type character varying(30) DEFAULT 'Cash'::character varying,
    currency character varying(10) DEFAULT 'NGN'::character varying,
    holder_id integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.accounts OWNER TO postgres;

--
-- Name: accounts_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.accounts_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.accounts_id_seq OWNER TO postgres;

--
-- Name: accounts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.accounts_id_seq OWNED BY public.accounts.id;


--
-- Name: holders; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.holders (
    holder_id integer NOT NULL,
    name character varying(100) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT holders_name_check CHECK ((length((name)::text) > 0))
);


ALTER TABLE public.holders OWNER TO postgres;

--
-- Name: holders_holder_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.holders_holder_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.holders_holder_id_seq OWNER TO postgres;

--
-- Name: holders_holder_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.holders_holder_id_seq OWNED BY public.holders.holder_id;


--
-- Name: transactions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.transactions (
    transaction_id integer NOT NULL,
    transaction_date date DEFAULT CURRENT_DATE NOT NULL,
    transaction_amount numeric(10,2) NOT NULL,
    category character varying(60),
    description text,
    transaction_type character varying(30) DEFAULT 'expense'::character varying NOT NULL,
    account_id integer,
    payment_method character varying(30) DEFAULT 'Cash'::character varying
);


ALTER TABLE public.transactions OWNER TO postgres;

--
-- Name: transactions_transaction_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.transactions_transaction_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.transactions_transaction_id_seq OWNER TO postgres;

--
-- Name: transactions_transaction_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.transactions_transaction_id_seq OWNED BY public.transactions.transaction_id;


--
-- Name: accounts id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.accounts ALTER COLUMN id SET DEFAULT nextval('public.accounts_id_seq'::regclass);


--
-- Name: holders holder_id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.holders ALTER COLUMN holder_id SET DEFAULT nextval('public.holders_holder_id_seq'::regclass);


--
-- Name: transactions transaction_id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.transactions ALTER COLUMN transaction_id SET DEFAULT nextval('public.transactions_transaction_id_seq'::regclass);


--
-- Data for Name: accounts; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.accounts (id, bank_name, balance, account_type, currency, holder_id, created_at) FROM stdin;
3	UBA	400000.00	Bank	NGN	3	2026-12-29 17:49:12.12568+01
\.


--
-- Data for Name: holders; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.holders (holder_id, name, created_at) FROM stdin;
3	Oluwadarasimi Adeniyi	2026-12-29 17:48:53.634418+01
\.


--
-- Data for Name: transactions; Type: TABLE DATA; Schema: public; Owner: postgres
--

COPY public.transactions (transaction_id, transaction_date, transaction_amount, category, description, transaction_type, account_id, payment_method) FROM stdin;
6	2026-12-29	600000.00	Opening Balance	Initial account balance	income	3	Opening Balance
7	2026-12-29	200000.00	Rent	Paid rent	expense	3	Transfer
\.


--
-- Name: accounts_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.accounts_id_seq', 3, true);


--
-- Name: holders_holder_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.holders_holder_id_seq', 3, true);


--
-- Name: transactions_transaction_id_seq; Type: SEQUENCE SET; Schema: public; Owner: postgres
--

SELECT pg_catalog.setval('public.transactions_transaction_id_seq', 7, true);


--
-- Name: accounts accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.accounts
    ADD CONSTRAINT accounts_pkey PRIMARY KEY (id);


--
-- Name: holders holders_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.holders
    ADD CONSTRAINT holders_pkey PRIMARY KEY (holder_id);


--
-- Name: transactions transactions_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.transactions
    ADD CONSTRAINT transactions_pkey PRIMARY KEY (transaction_id);


--
-- Name: idx_accounts_holder_bank; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX idx_accounts_holder_bank ON public.accounts USING btree (holder_id, bank_name);


--
-- Name: idx_accounts_holder_id; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_accounts_holder_id ON public.accounts USING btree (holder_id);


--
-- Name: idx_holders_name_unique; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX idx_holders_name_unique ON public.holders USING btree (lower((name)::text));


--
-- Name: idx_transactions_account; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_transactions_account ON public.transactions USING btree (account_id);


--
-- Name: idx_transactions_date; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_transactions_date ON public.transactions USING btree (transaction_date);


--
-- Name: accounts accounts_holder_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.accounts
    ADD CONSTRAINT accounts_holder_id_fkey FOREIGN KEY (holder_id) REFERENCES public.holders(holder_id) ON DELETE RESTRICT;


--
-- Name: transactions transactions_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.transactions
    ADD CONSTRAINT transactions_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.accounts(id);


--
-- PostgreSQL database dump complete
--

\unrestrict aVBROutEowkOzCKP9p3gZ44gRBakMhHgkFjHCQ5J6uv68thpIOSJg2vMp10GYj9

