# Brukerveiledning for clonsol

clonsol er en spillmaskin inne i datamaskinen. Du lager spill i Lisp, det
samme språket som boka *Common Lisp: En forsiktig introduksjon til symbolsk
koding* lærer deg. Skjermen er 128 ganger 128 punkter med 16 farger, og du
tegner figurer, lager kart, lyder og musikk i clonsol selv.

## Å starte

Start clonsol fra programmenyen (se etter **clonsol**), eller skriv
`clonsol` i et terminalvindu.

Denne veiledningen, «Funksjoner i clonsol» (`funksjoner.md`) og «Kom i gang med
clonsol» (`kom-i-gang-med-clonsol.html`), som bygger et helt spill fra bunnen av
og åpnes i nettleseren, ligger også i mappen `docs` i pakken du lastet ned,
eller i `~/.nix-profile/share/doc/clonsol/` hvis clonsol er installert med Nix.

Første gang clonsol starter, legger det eksempelspillene blant dine egne
spill. Konsollen ønsker deg velkommen og sier hvordan du åpner et av dem.

### Språket

clonsol snakker norsk eller engelsk. Det finnes én pakke for hvert språk, og
det er den som bestemmer. Vil du ha det andre, skriver du
`(use-language :en)` for engelsk eller `(use-language :no)` for norsk i
konsollen og starter clonsol på nytt. clonsol husker valget.
`clonsol --language en` velger det for én gang. Veiledningene og
eksempelspillene er fortsatt på språket til pakken du har.

## Konsollen (F1)

Konsollen er der du snakker med Lisp, akkurat som i boka. Skriv et uttrykk
og trykk Enter:

```lisp
(+ 2 3)
```

- **Opp** og **ned** henter det du skrev før.
- Har du ikke lukket alle parentesene, gir Enter en ny linje i stedet for å
  regne ut. Konsollen viser hvilken parentes som hører sammen med hvilken.
- Under det du skriver står det hvilke argumenter funksjonen du skriver,
  vil ha.
- **Tab** fullfører navnet du holder på å skrive. Passer flere navn, står de
  under det du skriver.
- `(help)` forteller kort hvordan alt virker, og `(help 'spr)` forteller hva
  `spr` gjør.

## Spillene dine

Trykk **Ctrl-O**, eller klikk på navnet på spillet øverst i vinduet, så får
du en liste over spillene dine og eksempelspillene. Velg et med pilene og
**Enter**, eller klikk på det. Det du ikke har lagret i spillet du forlater,
blir tatt vare på. Øverst i lista står «+ Nytt spill»: velg det, skriv
navnet og trykk **Enter**. **Esc** lukker lista.

Du kan også skrive kommandoer i konsollen:

| Hva du vil                    | Skriv                          |
|-------------------------------|--------------------------------|
| se alle spillene              | `(list-carts)`                 |
| lage et nytt spill            | `(new-cart "mitt-spill")`      |
| åpne et spill                 | `(load-cart "pong")`           |
| kjøre spillet                 | **Ctrl-R**, eller `(run-cart)` |
| stoppe spillet                | **Esc**                        |
| lagre                         | **Ctrl-S**, eller `(save-cart)`|

Navnet på et spill skrives med små bokstaver, tall og bindestrek, og det
begynner med en bokstav. Æ, ø og å går fint.

Esc stopper spillet og tar deg tilbake til konsollen og editorene. Trykker
du Esc igjen, fortsetter spillet der det var. Er noe åpent i en editor
(hjelpen med tastene, et søk, et navn du skriver eller noe du har valgt),
lukker Esc det først.

## Editorene

I alle fanene viser **F12** eller knappen **?** øverst hvilke taster som
virker der (i editorene for figurer, kart, lyder, musikk og noter gjør **?**
det samme). Nederst i vinduet står det hva du har valgt, og der kommer også
korte beskjeder som «Lagret pong.»; de forsvinner av seg selv etter noen
sekunder.

Tastene øverst på tastaturet bytter mellom dem:

| Tast | Editor  | Hva du gjør der                                           |
|------|---------|-----------------------------------------------------------|
| F1   | Konsoll | skriver Lisp og ser hva det blir                          |
| F2   | Kode    | skriver programmet til spillet                            |
| F3   | Figurer | tegner figurene (sprites), 8 ganger 8 punkter             |
| F4   | Kart    | legger figurene ut som et kart                            |
| F5   | Lyder   | lager lydeffekter, med musa eller som et piano på tastene |
| F6   | Musikk  | setter lyder sammen til sanger                            |
| F7   | Noter   | skriver musikk med noter, som i et partitur               |

I alle editorene angrer **Ctrl-Z**, og **Ctrl-Y** gjør om igjen.

I et bredt vindu har kodeeditoren **spillet og konsollen ved siden av koden**:

- **▶** over spillet (eller **F9**) kjører spillet der, og en gang til gir en
  pause. Knappene ved siden av kjører **ett bilde** om gangen (**F10**),
  starter spillet **på nytt**, og viser det i **hele vinduet**.
- Tastene går til én av de tre: koden, konsollen eller spillet. **Klikk** på
  den du vil bruke, eller trykk **F8** for å gå til den neste. Når spillet har
  tastene, er det en ramme rundt det, og **Esc** gir en pause.
- Spillet går videre mens du skriver. Endre en funksjon og trykk
  **Ctrl-Enter**, så ser du forskjellen med en gang. I konsollen under kan
  du spørre om en variabel eller endre den mens spillet går.
- **Ctrl-R** og **▶ Kjør** viser spillet i hele vinduet, som i de andre
  fanene. Går det allerede ved siden av koden, starter det på nytt der.

Er vinduet for smalt, vises bare koden.

I kodeeditoren:

- Navnene på spillets kodefiler står øverst. **Klikk** på et navn for å se
  den filen, eller bruk **Ctrl-PgUp** og **Ctrl-PgDn**. Får ikke alle
  navnene plass, viser **‹** og **›** i hver ende filen før og etter.
- **+ Ny fil** etter navnene (eller **Ctrl-N**) lager en ny kodefil: skriv
  navnet, for eksempel `fiender`, og trykk Enter. Den blir til
  `fiender.lisp`. Når spillet vokser, er det lettere å finne fram med
  fiendene i én fil og tegningen i en annen.
- Filen du ser på, har en **▾** ved navnet. Klikk på den for å gi filen
  **nytt navn**, **flytte** den til venstre eller høyre, eller **slette**
  den. Filene lastes i rekkefølgen de står i, fra venstre, så en fil som
  lager noe de andre trenger med en gang (en `defstruct` eller en
  `defmacro`), må stå til venstre for dem. Slettet du feil fil, henter
  **Ctrl-Z** den tilbake.
- **Ctrl og pil til venstre eller høyre** flytter et helt ord om gangen (et
  navn som `ny-ball` er ett ord). Holder du **Shift** også, velger du
  ordene. **Ctrl-Backspace** og **Ctrl-Delete** sletter et ord.
- **Dobbeltklikk** på et navn velger det, **trippelklikk** velger hele
  linjen.
- Streken helt til høyre viser hvor i filen du er, og hvor lang den er. Dra
  i den for å bla.
- **Ctrl-F** søker: alle treff på skjermen får en ramme, **Enter** går til
  neste og **Shift-Enter** til det før.
- **Ctrl-Enter** kjører formen der markøren står, så spillet bruker den nye
  koden med en gang. Svaret står etter formen, med en ⇒ foran. Har du
  **valgt** noe først, kjører Ctrl-Enter bare det: slik kan du prøve et
  kall inni en funksjon, eller se hva en variabel er, uten å gå til
  konsollen. Det koden **skriver ut** (med `print` eller `format`), vises
  i konsollen ved siden av koden. Er det ikke plass til den, vises det
  nederst under koden, og **Esc** tar det bort.
- Parentesene er **fete** og har farge etter hvor dypt de står: de ytterste
  er gule, de neste oransje, så blå, grønne, rosa og lilla. To parenteser
  med samme farge på samme nivå hører sammen.
- **Ctrl-H** viser dokumentasjonen til navnet ved markøren.
- **Ctrl-Space** fullfører et navn du har begynt å skrive.
- **Ctrl-D** går til der en funksjon er definert.
- **Ctrl-T** slår på kodetips: når du lagrer, får linjer med kode som er
  vanskelig å lese et lite merke, og står markøren der, kommer et forslag
  nederst.

## Figurer (F3)

På den store flaten tegner du én figur, eller en blokk på opptil 4 ganger 4
figurer («Blokk»). Med «Rutenett» på er det tynne linjer mellom punktene, så du ser
hvor store de er. Ruter i to gråfarger er farge 0: den er gjennomsiktig
når spillet tegner figuren. «Ved siden av hverandre» viser figuren tre
ganger tre, så du ser om bakke og vegger passer sammen.

Arket med alle de 256 figurene ligger ved siden av, 16 på hver rad, slik
spillet teller dem: figur 17 er den andre på den andre raden. Klikk på en
figur for å tegne den. Bla i arket med musehjulet, ved å dra med fingeren
eller i stolpen til høyre. Rammen viser hvilke figurer du tegner. Nederst
står nummeret på punktet og fargen under musa, og nummeret på figuren musa
peker på i arket; fargene i paletten har nummeret sitt på seg. Det er de
numrene du skriver i koden, som `(spr 17 x y)` og `(cls 1)`.

Knappene med bilder er først verktøyene, og etter dem de som speiler, snur,
kopierer, klipper ut, limer inn og tømmer, det du har valgt eller hele
figuren. Hold musa over en knapp for å se hva den gjør og tasten den har;
på telefonen holder du fingeren på den. Når du limer inn, følger det du kopierte med
musa til du trykker der det skal stå (Esc lar være). **Høyre museknapp**
tar fargen under musa uansett verktøy, og knappen på siden av en
pekepenn gjør det samme. Holder du **Shift** når du tegner et rektangel
eller en sirkel, blir den fylt; det blir den også med «Fylt» på.

## Kart (F4)

Kartet er 128 ruter bredt og 64 høyt, og hver rute er en figur fra arket
til høyre (i et smalt vindu ligger det nederst). Velg en figur i arket og
legg den ut med blyanten. Viskelæret tar ruter bort, og med blyanten gjør
**høyre museknapp** det samme. Hold musa over et verktøy for å se hva det
gjør og tasten det har.

Over arket ser du **hele kartet** i lite, med en ramme rundt den delen du
arbeider med. Klikk i det for å gå dit, eller dra i det for å flytte deg.

Du flytter deg rundt i kartet ved å dra med **midtre museknapp**, med
høyre (når du ikke plasserer eller visker), eller med venstre mens du
holder **mellomrom** nede. På telefonen drar du med to fingre. Stolpene
langs kanten viser hvor i kartet du er, og du kan dra i dem. Musehjulet
flytter kartet opp og ned, med **Shift** sidelengs, og med **Ctrl**
zoomer det.

Med «Skjermer» på er det en tydeligere linje for hver 16. rute: så mye av
kartet viser én skjerm i spillet. **Delete** tømmer det du har valgt, og
**Ctrl-X** klipper det ut.

Er noe tegnet over flere figurer, som et tre to figurer høyt, kan du legge
det ut med ett trykk: dra over figurene i arket, så blir de et stempel.
Musa viser stempelet blekt der det havner, og drar du med blyanten,
legges det ut ved siden av seg selv igjen og igjen. Dra med pipetten over
kartet for å bruke en bit av det som stempel. **Ctrl-C** kopierer det du
har valgt, og **Ctrl-V** gjør det til stempelet, så du legger det ut der
du trykker. Nederst står det hvor stort stempelet er.

## Noter (F7)

Her skriver du musikk slik du leser den: noter på notelinjer, med nøkkel,
tonart, taktart og takter. Har stykket flere instrumenter, står de under
hverandre som i et partitur, med taktene rett under hverandre og
taktstrekene gjennom alle linjene. Hver notelinje er ett instrument og
spiller på sin egen kanal, så et stykke kan ha opptil fire.

Det enkleste er å skrive med musa:

1. Velg hvor lang noten skal være: trykk på bildet av en helnote, halvnote,
   fjerdedel, åttendel eller sekstendel over notelinjene. Bildet med prikk
   gjør noten punktert.
2. Klikk på notelinjene der noten skal stå. En blek note viser hva du
   skriver før du klikker, og du hører noten med en gang.
3. Ble den for høy eller lav? Ta tak i noten og dra den opp eller ned.
4. Trykk **▶ Spill** for å høre stykket.

Nederst er det et **piano**. Trykker du på en tangent, skrives den noten
der den blå ruta står, og ruta flytter seg videre. Tangenten til noten du
nettopp skrev, er blå, så du ser hvor på pianoet notene på linjene ligger.
Er vinduet lavt, viker pianoet for notene.

Knappene **Skriv**, **Visk** og **Velg** bestemmer hva musa gjør på
notelinjene:

| Knapp | Hva musa gjør                                                          |
|-------|------------------------------------------------------------------------|
| Skriv | et klikk skriver en note, eller tar tak i noten som står der, så du kan dra den |
| Visk  | et klikk tar bort noten (den blir rød når du peker på den); dra for å ta flere |
| Velg  | et klikk setter den blå ruta der; dra langs notelinjene for å velge noter |

Etter bildene av notene kommer **pause**, **♯** og **♭** (noten en halvtone
opp eller ned) og **Slett**, som tar bort noten som er blå. Tallet eller
tegnet oppe i hjørnet på en knapp er tasten som gjør det samme.

I raden øverst spiller du stykket, velger **stykke** og lager et nytt,
legger til et instrument, og velger **tempo** (fjerdedeler i minuttet) og
om stykket skal **gjentas**.

Hver notelinje er ett instrument, og et stykke kan ha opptil fire.
**+ Instrument** legger til en notelinje nederst og spør med en gang
hvilket instrument den skal ha: fløyte, klarinett, obo, trompet, fiolin,
bass eller tromme. Navnet til venstre for hver notelinje har en **▾**:
klikk på det for å **bytte instrument** eller **nøkkel** (G-nøkkel eller
F-nøkkel) for den linjen, eller for å **fjerne notelinjen**. Ctrl-Z angrer
også dette.

**Mer** viser resten, det du sjelden trenger: **Navn** og **Slett stykke**,
**tonart**, **takt** (4/4, 3/4, 2/4, 6/8, 2/2 eller 3/8), **styrke**
(fra ppp til ff) for notelinjen den blå ruta står på, bindebue, noten et
trinn eller en oktav
opp og ned, sett inn og ta bort en takt, og kopier, klipp og lim inn.
clonsol husker om du vil ha dem framme.

Alt kan også gjøres med tastene, og det går fortest når du er blitt vant:

| Tast                    | Hva den gjør                                              |
|-------------------------|-----------------------------------------------------------|
| c d e f g a h           | skriver den noten, med tonartens ♯ og ♭                   |
| b                       | skriver b (h med ♭)                                       |
| 1 2 4 8 6               | helnote, halvnote, fjerdedel, åttendel, sekstendel        |
| .                       | punktert (halvparten lengre)                              |
| 0                       | pause                                                     |
| t                       | bindebue til neste note                                   |
| + og -                  | noten en halvtone opp eller ned                           |
| pil opp og ned          | noten ett trinn opp eller ned (med Ctrl: en oktav)        |
| pil venstre og høyre    | til forrige eller neste note (med Ctrl: takt)             |
| PgUp og PgDn            | til notelinjen over eller under                           |
| Delete                  | gjør noten ved markøren til pause                         |
| Insert og Ctrl-Delete   | setter inn eller tar bort en takt i alle linjene          |
| Shift og pil venstre/høyre | velger noter (med Ctrl: hele takter)                   |
| Shift og PgUp/PgDn      | tar med notelinjen over eller under                       |
| Ctrl-C, Ctrl-X, Ctrl-V  | kopierer, klipper ut og limer inn det valgte (eller takten) |
| mellomrom               | spiller stykket fra takten markøren står i                |

Noten havner i oktaven nærmest noten før, så en melodi går dit du venter.
Rett etter at du har skrevet en note, er det den + og -, pilene opp og ned
og Delete gjelder, så du kan rette den med en gang: skriv f og trykk +, så
blir det fiss. Delete tar den bort igjen, og neste bokstav skrives der den
stod. Flytter du markøren med pilene, gjelder tastene noten markøren står
på, og da gjør 1 2 4 8 6 og . den noten lengre eller kortere.

Hver note du skriver, hører du med en gang. Mellomrom spiller fra
begynnelsen av takten markøren står i. Tar du tak i en note med musa,
gjelder tastene og bildene av notene den: trykk på et annet bilde, så blir
noten så lang.

Har du valgt noen noter med Shift, flytter pilene opp og ned, + og - og
Ctrl med pilene alle de valgte notene på en gang, og Delete sletter dem.
Det du kopierer, limer du inn der markøren står, også i en annen notelinje
eller over en taktstrek.

**?** viser alle tastene, og trykker du **?** igjen, forsvinner de. Alle
stykkene i et spill må få plass i de 64 lydene og 64 mønstrene, og når
det begynner å bli trangt, står det i statuslinjen hvor mange som er
ledige. Knappen **Navn** (under **Mer**) gir stykket et nytt navn: skriv
det og trykk Enter. Husk å bytte navnet i koden også, der spillet sier
`(music 'stykke-1)`.

Når du har skrevet den siste takten full, går markøren videre til en ny
takt etter sluttstreken, så du kan skrive videre. Den takten er ikke en del
av stykket før du skriver noe i den: lar du den stå, forsvinner den når
du flytter markøren, og stykket slutter på den siste noten. Vil du ha en
stille takt til slutt, skriver du en pause der.

Skriver du en note som er lengre enn det som er igjen av takten, fortsetter
den i neste takt med en bindebue. Med **t** rett etter en note skriver du
den samme noten en gang til, bundet til den; står markøren på en note,
binder **t** den til neste note eller fjerner bindebuen. Bundne noter med
samme tone høres som én lang tone, og endrer du tonen eller sletter den,
følger de bundne notene med. Åttendeler og sekstendeler får bjelker, slag
for slag. Akkorder og trioler finnes ikke ennå.

I spillet spiller du stykket med navnet som står i statuslinjen, for
eksempel `(music 'stykke-1)`. clonsol gjør notene om til lyder og mønstre,
som du kan se i lydeditoren (F5) og musikkeditoren (F6). Det er lurt å se,
men endrer du dem der, blir endringene skrevet over neste gang du endrer
notene.

Eksempelspillene `arkade` og `notestykker` viser når lydeditoren og når
noteeditoren passer best, og «Musikk i clonsol» (`musikk.md`) forklarer
hvordan de er satt sammen.

## Fra sofaen: editorene på telefonen

Du kan tegne figurer og kart og skrive lyder, musikk og noter fra en
telefon eller et nettbrett, med penn eller finger. clonsol må kjøre på
maskinen, og telefonen må være på samme nett.

1. Skriv `(web-start)` i konsollen (eller start clonsol med `--web`).
2. Skann koden som kommer i konsollen med telefonen, eller skriv inn lenken.
3. Velg en editor øverst. Konsollen, koden og ▶ Kjør kan ikke brukes fra
   telefonen, så de står ikke der. Navnet på spillet øverst åpner listen
   over spillene.

Et kort trykk er et klikk. Hold pennen eller fingeren stille et halvt
sekund for å se hva en knapp gjør. Dra med to fingre for å bla. Knappen ⋯
ved høyre kant viser fire knapper til: **A−** og **A+** gjør teksten og
knappene mindre og større (telefonen husker det du velger), den neste
velger hvor lyden spilles (🔊 begge steder, 📱 bare telefonen, 💻 bare
maskinen), og ⌨ viser tastaturet. Er skjermen smal eller teksten stor, står
fanene på én rad og spillets navn og knappene på raden under. Lyden kommer
et lite øyeblikk etter at du trykker, så pianoet egner seg til å skrive
toner, ikke til å spille fort på. Alt du gjør, gjøres i det samme
spillet som på maskinen, og ↓ Lagre lagrer det.

Lenken er hemmelig: den som har den, kan endre spillet ditt. `(web-stop)`
stopper, og neste `(web-start)` lager en ny lenke.

Med Tailscale på maskinen og telefonen trenger ikke telefonen å være på
samme nett. Start clonsol med `--web --web-url` og adressen `tailscale
serve` gir maskinen, og med `--web-owner` og Tailscale-navnet ditt, så
virker lenken overalt der telefonen har Tailscale. Lenken har ingen
hemmelig del og er den samme hver gang: bare du, logget inn i Tailscale,
kommer inn.

## Å lese boka med clonsol

Alt boka ber deg skrive, kan du skrive i konsollen (F1). Kapittel 1 og 2
trenger ingen datamaskin.

- **Ett spill for hvert kapittel.** Lag for eksempel `(new-cart "kapittel-6")`
  og skriv funksjonene dine i kodeeditoren (F2). Ctrl-Enter gjør dem klare
  til bruk i konsollen, og Ctrl-S tar vare på dem. Det du skriver bare i
  konsollen, er borte neste gang du starter clonsol. Et slikt spill trenger
  ingen `draw` eller `update`.
- **Filer (kapittel 9).** Boka bruker filer som `/usr/dst/tømmer.dat`, og
  den mappen finnes ikke hos deg. Skriv bare filnavnet, `"tømmer.dat"`, så
  havner filen i mappen `files` inni mappen til spillet du har åpent. Der
  kan den aldri komme i veien for spillets egne filer. Filer du lager selv,
  blir ikke med i sikkerhetskopiene eller i `(export-cart)`.
- **Navn som er tatt.** Noen ganger viser boka hvordan en funksjon fra Common
  Lisp kunne vært skrevet, som `nth` i kapittel 6. Den kan du ikke definere
  på nytt, men du kan gi din egen et annet navn, som `min-nth`.
- **Strukturer (kapittel 12).** Endrer du en `defstruct` mens spillet går,
  for eksempel med et nytt felt, passer ikke verdiene spillet alt har
  laget, med den nye. Panelet forklarer det, og «Start spillet helt på
  nytt» lager nye verdier.
- **Kompilering (kapittel 14).** clonsol kompilerer hver funksjon med en gang
  du definerer den. Derfor blir den ikke raskere av `compile`, selv om boka
  viser at den blir det.
- Bokas verktøy (`step`, `sdraw`, `dtrace`, `dribble`, `ppmx` og de andre)
  virker i konsollen. Meldingene Lisp skriver selv, for eksempel fra
  `describe` og `time`, er på engelsk og ser litt annerledes ut enn i boka.

## Når noe går galt

Da kommer et panel med en forklaring på norsk, og noen valg. Spillet venter
mens du ser på det:

- Les forklaringen. Den sier ofte hva som er feil og hvor.
- **g** på et kall i lista viser koden der det skjedde, under panelet, og
  flytter tastaturet dit.
- **Enter** på et kall viser variablene i det, og **Enter** på en variabel
  viser hva den inneholder, del for del (Backspace går tilbake).
- Under panelet ligger det du holdt på med: koden eller konsollen. **Tab**
  flytter tastaturet dit, og **Esc** tar deg tilbake til valgene. Der virker
  tastene og musa som ellers: piltastene, hjulet, klikk og Ctrl-F i koden,
  og **Ctrl-Enter** regner ut funksjonen du har rettet. Et klikk under
  panelet flytter også tastaturet dit, og et klikk på panelet tilbake.
- **F1** henter fram konsollen under panelet, og **F2** koden igjen.
  Konsollen regner der kallet du har valgt i kallstakken er, så du kan
  skrive navnet på en variabel i kallet og se hva den inneholder, eller
  regne med den: `(* fart 2)`. Har du ikke valgt noe kall, gjelder det
  innerste av dine egne.
- Velg **Prøv igjen** når koden er rettet, så fortsetter spillet. Det er
  alltid valg nummer 1, så **1** eller **Enter** velger det. Under «Flere
  valg» kommer valg som Lisp selv tilbyr. Noen av dem ber deg skrive en
  verdi i konsollen; **Esc** går tilbake til valgene.
- Kallstakken viser kallene til dine egne funksjoner og kallet som gikk
  galt. Kallene inni clonsol og Lisp er samlet i én linje nederst; **Enter**
  på den viser dem.
- **r** på et kall i lista kjører akkurat det kallet på nytt, med den
  rettede funksjonen, og programmet fortsetter derfra. Det samme gjør
  `(restart-frame)` i konsollen.

## Lagring og sikkerhetskopier

Spillene ligger i mappen `~/.local/share/clonsol/carts/`, ett spill i hver
mappe. Filene der er vanlig Lisp-tekst.

- **Ctrl-S** lagrer, uansett hvilken editor du er i. Nederst i vinduet står
  det «Lagret» og navnet på spillet. Før hver lagring tar clonsol vare på den
  forrige utgaven, så du kan gå tilbake til den.
- Hvert minutt lagres det du har endret i en egen sikkerhetskopi, så du
  ikke mister noe om datamaskinen skulle slå seg av. Det samme skjer når du
  åpner et annet spill og når du lukker clonsol, så det du ikke har lagret,
  blir aldri borte.
- Sikkerhetskopiene ligger i `~/.local/share/clonsol/backups/`. clonsol tar
  vare på de 20 siste, og av de eldre den nyeste fra hver time det siste
  døgnet og fra hver dag den siste måneden.
- Sier konsollen at det finnes en nyere autolagring, henter
  `(restore-autosave)` den fram. Den er ikke lagret før du trykker Ctrl-S.
- `(list-backups "mitt-spill")` viser sikkerhetskopiene, den nyeste først,
  og `(restore-cart "mitt-spill")` henter tilbake den nyeste. Vil du ha en
  eldre, skriv navnet på den også: `(restore-cart "mitt-spill"
  "2026-11-28T14-05-00")`. Det du hadde før, blir selv en sikkerhetskopi.
- `(delete-cart "mitt-spill")` sletter et spill ved å flytte det til
  sikkerhetskopiene, så `(restore-cart "mitt-spill")` kan hente det
  tilbake. `(rename-cart "mitt-spill" "nytt-navn")` gir det et nytt navn.

Vil du ta vare på spillene dine et annet sted (en minnepinne, en annen
datamaskin), kopier hele mappen `~/.local/share/clonsol/`. Det åpne spillet
kan også pakkes i én fil med `(export-cart)`, som legger filen
`mitt-spill.cart` i hjemmemappen din, og den kan pakkes ut igjen med
`(import-cart "~/mitt-spill.cart")`. Med et annet navn, som
`(export-cart "kopi.cart")`, havner filen også i hjemmemappen. Navnet må
slutte på `.cart`, og filen kan ikke legges blant spillenes egne filer.
`(import-cart "kopi.cart")` leter også i hjemmemappen. Heter filen noe som
ikke kan være navnet på et spill, som `Mitt Spill.cart`, gir du spillet et
navn selv: `(import-cart "Mitt Spill.cart" "mitt-spill")`.

## Spillet på en nettside

Når et spill er ferdig, kan det spilles i en hvilken som helst nettleser,
også på en telefon, uten clonsol:

- `(export-web :single-file t)` lager én fil, `mitt-spill.html`, i
  hjemmemappen din. Den kan sendes til noen og åpnes rett fra disken med et
  dobbeltklikk. Ved siden av ligger `mitt-spill-LISENSER.txt`, som forteller
  hva spillerprogrammet inne i filen er laget av. Det samme står på
  nettsiden, bak knappen «Lisenser», så det holder å sende `.html`-filen.
- `(export-web)` lager mappen `mitt-spill-web` med `index.html`,
  `raclette.js`, `raclette-web.js`, `raclette-web.wasm`, spillet som
  `.cart`-fil og `LISENSER.txt`.
  Mappen er mindre og ment for å legges ut på en nettside (for eksempel
  itch.io); fra disken vil nettlesere ikke åpne den.

Nettsiden får spillet slik det er lagret, så trykk Ctrl-S først. Piltastene,
Z og X (og S, F, E, D, Q og W for spiller 2) virker som i clonsol, og en
spillkontroll virker også. På en telefon kommer det knapper på skjermen.
Lyden starter når du trykker første gang, for nettlesere spiller ikke lyd
før det. Blir det en feil i spillet, står forklaringen på skjermen; det er
ingen omstartspanel der, så rett feilen i clonsol og lag nettsiden på nytt.

## Oppdatering

Når clonsol blir oppdatert, blir spillene dine liggende der de er: de ligger
i din egen mappe, ikke i programmet. Neste gang du starter clonsol etter at
en ny utgave er installert, er det den nye.

## Å få hjelp

- **Funksjoner i clonsol** (`funksjoner.md`, ved siden av denne
  veiledningen) forteller om alle funksjonene for å tegne, lese tastene og
  spille lyd, med eksempler.
- `(help)` i konsollen.
- **Ctrl-H** i kodeeditoren viser hva navnet ved markøren gjør.
- `(describe 'navn)` og `(documentation 'navn 'function)` forteller om en
  funksjon, og `(apropos "del-av-navn")` finner navn.
- Bokas verktøy virker i konsollen: `sdraw`, `dtrace`, `step`, `ppmx`,
  `inspect` og de andre.
- I inspektøren (`(inspect verdi)`, eller Enter på en variabel i panelet)
  gir **s** delen du står på en ny verdi, og **x** regner ut noe med
  `*inspected*`, som er verdien du ser på.
- En voksen kan koble seg til clonsol fra Emacs og hjelpe til mens spillet
  går. Det står i `docs/helping.md`.
