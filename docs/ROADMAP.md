# Co można wprowadzić w D01i Tweakz

| Priorytet | Funkcja | Pierwsza wersja |
| --- | --- | --- |
| 1 | Podgląd zmian i cofanie pojedynczych operacji | Profil sieciowy pokazuje bieżącą i docelową wartość, wymagania wobec adaptera i informację o restarcie. Cofnięcie korzysta z zapisanego stanu konkretnej operacji. |
| 2 | Pomiar przed i po zastosowaniu profilu | Zmierz medianę opóźnienia, jitter i utratę pakietów przed i po, tym samym protokołem i wobec tego samego celu. Pokaż liczbę próbek i możliwość eksportu wyników. |
| 3 | Samoobsługa urządzeń PREMIUM | Pokaż termin ważności i zajęte sloty. Wykorzystaj istniejące API do dezaktywacji bieżącego urządzenia. Dla usunięcia utraconego urządzenia zaprojektuj osobne uwierzytelnienie właściciela licencji. |
| 4 | Diagnostyka klienta Windows | Dodaj eksport wersji systemu i klienta, statusu API oraz błędów ostatniego profilu. Pomiń klucze licencji, tokeny i identyfikatory sprzętowe. |
| 5 | Testy wydań w maszynach wirtualnych | Uruchamiaj próbę zastosowania i cofnięcia zmian na Windows 11 Home i Pro. Uwzględnij dwa adaptery, awarię zapisu stanu i zmianę aktywnego planu zasilania pomiędzy operacjami. |
| 6 | Próby odtworzenia kopii i test panelu WWW | Odtwarzaj zaszyfrowaną kopię na osobnej instancji PostgreSQL. W przeglądarce sprawdzaj logowanie z MFA, utworzenie licencji i wylogowanie. |

Pierwsze wydanie funkcji obejmuje jeden profil sieciowy. Warunkiem odbioru jest zgodność podglądu z rzeczywistymi zmianami i możliwość cofnięcia udanych operacji po częściowym błędzie.
