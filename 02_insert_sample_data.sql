-- ============================================================
-- Position Reporting Tool - Sample Data
-- ============================================================

INSERT INTO dbo.Position
    (FundCode, InstrumentId, TotalAmountPortfolioCcy, TotalAmountInstrumentCcy, PortfolioCurrency, InstrumentCurrency)
VALUES
    -- Fund A (USD-based fund)
    ('FUND-A', 'AAPL',     150000.00,  150000.00, 'USD', 'USD'),
    ('FUND-A', 'MSFT',     200000.00,  200000.00, 'USD', 'USD'),
    ('FUND-A', 'SAP.DE',    85000.00,   78200.00, 'USD', 'EUR'),
    ('FUND-A', 'SHEL.L',    62000.00,   49500.00, 'USD', 'GBP'),
    ('FUND-A', '7203.T',    45000.00, 6750000.00, 'USD', 'JPY'),

    -- Fund B (EUR-based fund)
    ('FUND-B', 'SAP.DE',   120000.00,  120000.00, 'EUR', 'EUR'),
    ('FUND-B', 'SIE.DE',    95000.00,   95000.00, 'EUR', 'EUR'),
    ('FUND-B', 'AAPL',     180000.00,  196200.00, 'EUR', 'USD'),
    ('FUND-B', 'SHEL.L',    70000.00,   60900.00, 'EUR', 'GBP'),
    ('FUND-B', 'NESN.SW',   55000.00,   52250.00, 'EUR', 'CHF'),

    -- Fund C (GBP-based fund)
    ('FUND-C', 'SHEL.L',   110000.00,  110000.00, 'GBP', 'GBP'),
    ('FUND-C', 'BP.L',      88000.00,   88000.00, 'GBP', 'GBP'),
    ('FUND-C', 'MSFT',     140000.00,  176400.00, 'GBP', 'USD'),
    ('FUND-C', 'SAP.DE',    60000.00,   69600.00, 'GBP', 'EUR'),
    ('FUND-C', '7203.T',    35000.00, 6580000.00, 'GBP', 'JPY');
GO
