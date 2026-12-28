# Musikk i clonsol

clonsol har to måter å lage musikk på. Begge ender i de samme lydene og
mønstrene, og spillet spiller dem med `music`. Forskjellen er hvordan du
skriver dem:

| | Lyder og mønstre (F5 og F6) | Noter (F7) |
|---|---|---|
| Du skriver | én tone om gangen, med bølgeform, styrke og effekt | noter med lengde, i takter, med tonart og taktart |
| Flere instrumenter | fire kanaler, hver med sin lyd i hvert mønster | notelinjer under hverandre, som et partitur |
| Passer best for | lydeffekter, trommer, toner som glir eller faller, raske akkorder | melodier, flerstemt musikk, alt du kunne spilt fra noter |
| Eksempelspill | `arkade` | `notestykker` |

Åpne eksempelspillene med `(load-cart "arkade")` eller
`(load-cart "notestykker")` i konsollen, og kjør dem med Ctrl-R. Øverst i
koden (F2) står det hvordan hvert av dem er satt sammen.

## Litt om lyd i clonsol

- En **lyd** (F5) er opptil 32 toner. Hver tone har en tonehøyde, en
  **bølgeform** (trekant, sagtann, firkant, puls, smal puls, sinus eller
  støy), en **styrke** fra 0 til 7 og en **effekt**. Lyden har en **fart**:
  hvor mange tikk hver tone varer, og det er 120 tikk i sekundet.
- Et **mønster** (F6) har fire **kanaler**, og hver kanal spiller én lyd
  (eller ingenting). Mønstrene spilles etter hverandre. Et mønster med
  «|: start» og et med «:| slutt» lager en løkke; etter «stopp» slutter
  musikken.
- Det er 64 lyder og 64 mønstre i hvert spill.
- En tone som er lik tonen før, høres som én lang tone. Fire like toner
  etter hverandre er derfor en lang tone, ikke fire korte.

## Finn fram i lydeditoren

- Til venstre for søylene står det hva hvert felt er: **Tone** (hvor høy
  tonen er), **Styrke**, **Bølge** og **Effekt**. De svake linjene over
  tonefeltet er hver C, med navnet ved siden av: C3, C4, C5 og så videre.
- Fargen på en søyle er bølgeformen. Knappene for bølgeformene har den
  samme fargen nederst, så du ser hvilken farge som er hvilken.
- Hold musa over en tone, så står nummeret, navnet (som «e4»),
  bølgeformen, styrken og effekten nederst i vinduet.
- Til venstre står en **liste over lydene** spillet har, med nummer, navn og
  et lite bilde av tonene. Trykk på en for å åpne den. **Ny lyd** over
  listen åpner den første ledige.
- **Alle ▾** viser alle de 64 lydene, også de tomme, som er grå. I et smalt
  vindu, der det ikke er plass til listen, finner du lydene der.
- Når du bytter lyd, står markøren på den første tonen. **Home** flytter
  den dit, og **End** til rett etter den siste tonen, der lyden fortsetter.
- Lydeditoren og musikkeditoren åpner på den første lyden og det første
  mønsteret spillet har, ikke nødvendigvis nummer 0.
- Musikkeditoren (F6) har den samme listen. Trykk på en lyd for å høre den,
  og **dra den til en kanal** for å legge den der. Hver kanal har også sin
  egen **Alle ▾**: trykk på en lyd der, så kommer den i kanalen.
- Øverst i musikkeditoren er sangen en rekke kort, ett for hvert mønster.
  **Venstre og høyre** går til mønsteret før og etter, **opp og ned** til
  kanalen over og under.
- Lyder som er laget i koden med `defsfx`, får de høyeste ledige numrene,
  fra 63 og nedover. Er lyd 0 tom, ligger lydene kanskje i den andre
  enden: se etter under **Alle ▾**.

## arkade: lyd bygd tone for tone

Arkade har lydeffekter (hopp, mynt, laser, eksplosjon, power-up) og en
liten sang som går i ring. Ingenting av det står godt i noter, men alt er
lett å lage i lydeditoren:

| Lyd | Navn | Slik er den laget |
|---|---|---|
| 0 | hopp | firkant; c4 e4 g4 c5 e5 med effekten **gli**, så hver tone glir opp fra den før |
| 1 | mynt | puls; h5 og så e6, som dør ut med **ut** til slutt |
| 2 | eksplosjon | **støy** med **fall**, lavere og svakere for hver tone |
| 3 | laser | sagtann med **fall**: tonen faller til ingenting |
| 4 | power-up | trekant; en brutt akkord som går fort oppover |
| 8 | trommer | støy: lav tone med fall er stortromme, høy tone med ut er skarptromme, veldig høy og svak tone er hi-hat |
| 9 | trommevirvel | de samme trommene, med en virvel på slutten |
| 10 | bass | trekant; grunntonen, oktaven over, og et **gli** ned til kvinten |
| 11 | akkorder | puls; fire og fire toner med **rask arp** |
| 12 | melodi-a | firkant; melodien første gang, med **vibrato** på de lange tonene |
| 13 | melodi-b | firkant; melodien andre gang |

**Akkorder av én kanal.** En kanal kan bare spille én tone om gangen. Lyd
11 lurer øret: effekten «rask arp» hopper mellom de fire tonene i gruppen
(a c e a) så fort at de høres som akkorden a-moll. Slik lagde de gamle
spillmaskinene akkorder.

**Trommer av støy.** Støy har ingen tone, men tonehøyden bestemmer hvor
lys den er. En lav støy som faller, høres som en stortromme; en lys, kort
støy som en skarptromme.

**Mønstrene:**

| Mønster | Kanal 0 | Kanal 1 | Kanal 2 | Kanal 3 | Flagg |
|---|---|---|---|---|---|
| 0 | trommer | bass | akkorder | – | \|: start |
| 1 | trommer | bass | melodi-a | – | |
| 2 | trommer | bass | melodi-b | – | |
| 3 | trommevirvel | bass | akkorder | – | :\| slutt |

Bassen og trommene er de samme lydene i alle mønstrene: én lyd kan brukes
så mange ganger du vil. Kanal 3 er tom med vilje. Spillet starter musikken
med `(music 0 :channels '(0 1 2))`, så musikken bare bruker tre kanaler, og
spiller lydeffektene med `(sfx 'hopp :channel 3)`. Da stjeler ikke et hopp
melodien.

Du må ikke gjøre det slik. Med bare `(music 0)` og `(sfx 'hopp)` finner
lydeffekten selv en kanal musikken ikke spiller på akkurat da, og bruker
musikken alle fire, låner den den siste til lyden er ferdig. Å si kanalene
selv er for når du vil bestemme hvilken stemme som må vike.

## notestykker: musikk skrevet med noter

Notestykker har tre stykker. I noteeditoren (F7) velger du stykke med
«Stykke» øverst til venstre.

**fader-jakob** er «Fader Jakob» som kanon for fløyte, klarinett, fiolin
og bass, i F-dur (én ♭) og 4/4. Hver stemme begynner to takter etter den
over: fiolinen en oktav høyere, bassen en oktav lavere i F-nøkkel. I
partituret ser du de samme taktene komme igjen nedover, to takter lenger
til høyre for hver linje.

**ode-til-gleden** er Beethovens «Ode til gleden» i D-dur (to ♯) og 4/4,
for trompet, bass og tromme. Melodien har en punktert fjerdedel og en
åttendel på slutten av linjene, og i tredje linje går den ned til en a
under notelinjene, med hjelpelinjer. Stykket gjentas, og det ser du på
gjentakelsestegnet til slutt.

**liten-vals** er en liten vals i 3/4 og Ess-dur (tre ♭), for fiolin og
bass. Bassen spiller grunntone, ters og kvint i hver takt. I takt 4 står
en a med ♮: den går utenom tonarten, og tegnet gjelder til taktstreken.

Spillet spiller dem med navnet: `(music 'fader-jakob)`,
`(music 'ode-til-gleden)` og `(music 'liten-vals)`.

### Hvordan notene blir til lyd

Hver gang du endrer notene, gjør clonsol dem om til lyder og mønstre:

- Et **mønster** er så mange hele takter som får plass i 32 sekstendeler:
  to takter i 4/4 og 3/4, fire i 2/4.
- Hver **notelinje** blir én lyd i hvert mønster, på sin egen kanal:
  første linje på kanal 0, andre på kanal 1, og så videre.
- En **sekstendel** er én tone i lyden. En fjerdedel er fire like toner, en
  halvnote åtte. Kommer den samme noten to ganger etter hverandre, dør den
  første ut på slutten, så du hører to toner.
- **Tempoet** blir farten til lyden. Ved tempo 100 varer en sekstendel 18
  tikk, ved 120 er det 15.
- **Instrumentet** velger bølgeformen: fløyte er sinus, klarinett firkant,
  obo puls, trompet smal puls, fiolin sagtann med vibrato, bass trekant og
  tromme et kort slag av støy.
- Takter som er helt like, deler lyd. Kanonen bruker derfor 16 lyder, ikke
  28.
- Lydene og mønstrene får de høyeste ledige numrene (i notestykker lyd 28
  til 63 og mønster 45 til 63), så de lave numrene er ledige for det du
  lager selv i F5 og F6. Lydene heter for eksempel «fader-jakob-1».

Se gjerne på dem i lydeditoren og musikkeditoren: der ser du hvordan
notene ble til toner. Men endrer du dem der, blir det skrevet over neste
gang du endrer notene. Det er notene du skal endre.

## Prøv selv

- Åpne lyd 0 i `arkade` og gi tonene en annen effekt. Trykk Z i spillet.
- Lag en ny lyd i lydeditoren, og spill den med `(sfx 5)` i konsollen.
- Trykk på **Alle ▾** i lydeditoren i `notestykker`, og se hvilke lyder
  notene ble til.
- Bytt instrument på en notelinje i `notestykker` og spill stykket igjen.
- Skriv en melodi du kan fra før i et nytt stykke, og spill den med
  `(music 'stykke-4)`.
- Skriv bassen til «Fader Jakob» i musikkeditoren i stedet: hva er lettest?
