-- L6 - Le siège (BANQUE) autorise chaque site à lire les données centrales dont il extrait son fragment.
GRANT SELECT ON mission TO site_marseille, site_toulon, site_avignon;
GRANT SELECT ON inscription TO site_marseille, site_toulon, site_avignon;
EXIT
