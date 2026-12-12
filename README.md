# Lavin-test – testapp för iPhone

En första testapp för att mäta vad som fungerar genom snö. Den ersätter **inte** en riktig lavinsändare (t.ex. Barryvox), men är bättre än ingenting.

## Vad appen gör

**Sänd** (telefonen som grävs ner)
- Spelar ett frekvenssvep ("chirp") i pulser, standard 800–1600 Hz, 1 s svep var 3:e sekund.
- Spelar även i ljudlöst läge och med låst skärm. Appen får inte själv höja volymen, så den varnar om volymen inte står på max och visar ett volymreglage.
- Sänder en Bluetooth-fyr hela tiden, även i bakgrunden.

**Ta emot** (telefonen som söker)
- Lyssnar med matched filter, alltså letar efter exakt samma svep, fyra gånger per sekund.
- "Tampen brenner": två kort som visar Iskallt / Kallt / Ljummet / Varmt / Det bränns! och om det blir varmare eller kallare, ett för ljudet och ett för Bluetooth.
- Visar signalstyrkan i dB, ett diagram över senaste minuten och pulsintervallet (✓ när det stämmer med sändarens rytm, vilket bekräftar att det verkligen är signalen).
- **Automatisk återgång till sändning** om telefonen varken rörs vid eller rör sig under vald tid (30 s – 5 min, standard 2 min). Rörelsesensorn räknar att bära telefonen som aktivitet, så en sökande som går omkring nollställer nedräkningen, men en telefon som ligger still (begravd) växlar till Sänd.
- Spara mätning med anteckning (djup, avstånd, snötyp). Loggen kan delas som CSV.

**Signalinställningar**: färdiga val A–D (500–1000, 800–1600, 1000–2000, 500–2000 Hz) plus reglage för frekvens, svepets längd och tid mellan pulser. **Båda telefonerna måste ha samma inställningar.**

## Installera på din iPhone

1. Du behöver en Mac med Xcode 16 eller senare och ett (gratis) Apple-konto.
2. Öppna `LavinTest.xcodeproj` i Xcode.
3. Klicka på projektet LavinTest > fliken *Signing & Capabilities* > välj ditt konto under *Team*. Om Xcode klagar på Bundle Identifier, ändra `com.lavinapp.testapp` till något eget, t.ex. `com.dittnamn.lavintest`.
4. Koppla iPhonen med kabel, välj den överst i Xcode och tryck ▶︎.
5. Första gången: på iPhonen, slå på *Inställningar > Integritet och säkerhet > Utvecklarläge*, och godkänn utvecklaren under *Inställningar > Allmänt > VPN och enhetshantering*.
6. Gör samma sak med den andra telefonen. Med gratiskonto gäller installationen i 7 dagar.

## Förslag på testprotokoll

1. **Kalibrera i luften**: lägg sändaren på 5 m avstånd i tyst miljö. Notera dB för förval A–D.
2. **Brusnivå**: kör Ta emot utan sändare. Rent brus ger ca 11–14 dB. Gränsen för "signal" är 16 dB och kan justeras.
3. **I snö**: gräv ner sändaren (i en plastpåse) på 0,5 m, 1 m och 1,5 m djup i packad snö. Mät rakt ovanför och på 2, 5 och 10 m avstånd. Testa alla förval och spara varje mätning med anteckning.
4. **Bluetooth**: notera RSSI (dBm) på samma platser. Gränserna för varmt/kallt är gissningar som vi justerar efter dina mätningar.
5. **Återgång**: lägg mottagaren still och kontrollera att den växlar till Sänd efter vald tid.
6. Dela CSV-loggen hit, så justerar vi frekvens, gränser och algoritm.

## Kända begränsningar i den här versionen

- Koden är skriven men inte byggd ännu (ingen Mac i min miljö). Får du ett byggfel i Xcode, skicka felmeddelandet så rättar jag det.
- Sändningen startar direkt när du väljer Sänd. Automatisk start vid fall + stillhet kommer i nästa version.
- Ingen UWB (exakt avstånd och riktning) än. Det kräver att telefonerna parkopplas först och är en senare version.
- Bluetooth-räckvidden genom snö är okänd. Det är just det vi ska mäta.
