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

## Installera på din iPhone från Windows (Sideloadly)

1. **Hämta appen**: gå till fliken [Actions](../../actions) här på GitHub, klicka på senaste gröna körningen och ladda ner **LavinTest-ipa** längst ner. Packa upp zip-filen, så får du `LavinTest.ipa`.
2. **Installera iTunes** från apple.com (inte Microsoft Store-versionen) så att Windows känner igen iPhonen. Sideloadly behöver det.
3. **Installera Sideloadly** från sideloadly.io.
4. Koppla iPhonen med kabel, lås upp den och tryck *Lita på* den här datorn.
5. Öppna Sideloadly, dra in `LavinTest.ipa`, skriv in ditt Apple-ID och tryck **Start**. Sideloadly signerar appen med ditt Apple-ID.
6. På iPhonen: slå på *Inställningar > Integritet och säkerhet > Utvecklarläge* (telefonen startar om). Gå sedan till *Inställningar > Allmänt > VPN och enhetshantering* och lita på ditt Apple-ID.
7. Gör samma sak med den andra telefonen.

Med ett gratis Apple-ID slutar appen fungera efter 7 dagar. Kör då steg 5 igen.

### Med Mac istället
Öppna `LavinTest.xcodeproj` i Xcode 16+, välj ditt konto under *Signing & Capabilities > Team*, koppla iPhonen och tryck ▶︎.

## Förslag på testprotokoll

1. **Kalibrera i luften**: lägg sändaren på 5 m avstånd i tyst miljö. Notera dB för förval A–D.
2. **Brusnivå**: kör Ta emot utan sändare. Rent brus ger ca 11–14 dB. Gränsen för "signal" är 16 dB och kan justeras.
3. **I snö**: gräv ner sändaren (i en plastpåse) på 0,5 m, 1 m och 1,5 m djup i packad snö. Mät rakt ovanför och på 2, 5 och 10 m avstånd. Testa alla förval och spara varje mätning med anteckning.
4. **Bluetooth**: notera RSSI (dBm) på samma platser. Gränserna för varmt/kallt är gissningar som vi justerar efter dina mätningar.
5. **Återgång**: lägg mottagaren still och kontrollera att den växlar till Sänd efter vald tid.
6. Dela CSV-loggen hit, så justerar vi frekvens, gränser och algoritm.

## Kända begränsningar i den här versionen

- Sändningen startar direkt när du väljer Sänd. Automatisk start vid fall + stillhet kommer i nästa version.
- Ingen UWB (exakt avstånd och riktning) än. Det kräver att telefonerna parkopplas först och är en senare version.
- Bluetooth-räckvidden genom snö är okänd. Det är just det vi ska mäta.
