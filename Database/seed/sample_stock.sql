/* DEVELOPMENT sample data: spare parts in STOCK, so job cards that use parts can
   be completed while testing. Runs automatically only in the Development
   environment, and only inserts parts that do not exist yet.
   (Option 10 owns the full seed script; this is just enough for Option 1.) */
INSERT dbo.STOCK (PartName, Quantity, UnitPrice, UpdatedAt)
SELECT v.PartName, v.Quantity, v.UnitPrice, SYSUTCDATETIME()
FROM (VALUES
    (N'Front brake pads',          10, 8500),
    (N'Engine oil 5W-30 (4L)',     20, 12500),
    (N'Spark plug',                40, 1800),
    (N'Oil filter',                25, 1500),
    (N'Air filter',                15, 2200),
    (N'AC compressor',              2, 65000),
    (N'Car battery 65Ah',           6, 24500),
    (N'Wrap film (matte black)',    3, 85000),
    (N'Sport exhaust system',       1, 120000),
    (N'Brake fluid DOT4 (1L)',     12, 1800)
) AS v (PartName, Quantity, UnitPrice)
WHERE NOT EXISTS (SELECT 1 FROM dbo.STOCK AS s WHERE s.PartName = v.PartName);
GO
