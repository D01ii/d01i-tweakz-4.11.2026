# Testy — D01i Tweakz Backend

## Uruchomienie

Testy wymagają lokalnego, wydzielonego PostgreSQL. Zacznij od utworzenia baz `d01i_test_admin`, `d01i_test_license`, `d01i_test_migrations`, `d01i_test_ratelimit`, `d01i_test_refreshwin`, `d01i_test_secrets` i `d01i_test_security`. Rola testowa musi być ich właścicielem i mieć `CREATEDB` na test współbieżności migracji.

```bash
cd backend
TEST_DATABASE_URL='postgresql://test_user:pass@127.0.0.1:5432/d01i_test' npm test
```

Adres podaje bazową nazwę bazy. Każdy zestaw dopisuje własny sufiks, także w procesach potomnych. Bez adresu zestawy używają lokalnego gniazda w `/tmp/d01i-pgdata`. Testy odtwarzają schemat `public` w wyznaczonych bazach testowych. Test współbieżności tworzy i usuwa osobną bazę z losowym sufiksem.

Pakiet obejmuje testy API licencji, panelu i operacji administratora, MFA, niedostępności bazy, migracji oraz konfiguracji. `npm test` pokazuje aktualną liczbę i wynik testów.
