-- Idempotent TEST printer configuration seed.
WITH seeded_printers AS (
  INSERT INTO public.printers (restaurant_id, name, ip_address, port, is_active)
  VALUES
    ('0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1', 'Cashier Printer', '192.168.123.100', 9100, true),
    ('0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1', 'Kitchen Printer', '192.168.123.101', 9100, true),
    ('0e8715e7-ccf7-4e26-8bd0-4bd8572f9fd1', 'Hookah Printer', '192.168.123.102', 9100, true)
  ON CONFLICT (restaurant_id, name) DO UPDATE
  SET ip_address = EXCLUDED.ip_address,
      port = EXCLUDED.port,
      is_active = EXCLUDED.is_active,
      updated_at = now()
  RETURNING id, name
)
INSERT INTO public.printer_responsibilities (printer_id, responsibility)
SELECT seeded_printers.id, assignments.responsibility
FROM seeded_printers
JOIN (
  VALUES
    ('Cashier Printer', 'RECEIPT'),
    ('Cashier Printer', 'REPORT'),
    ('Kitchen Printer', 'FOOD'),
    ('Kitchen Printer', 'DRINK'),
    ('Hookah Printer', 'HOOKAH')
) AS assignments(name, responsibility)
  ON assignments.name = seeded_printers.name
ON CONFLICT (printer_id, responsibility) DO NOTHING;
