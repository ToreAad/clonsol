# Funksjoner i clonsol

Dette er alle funksjonene clonsol har for å lage spill: tegne, skrive, lese
tastene, spille lyd og musikk, og styre spillene dine. Resten (regning,
lister, `if`, `defun` og så videre) er vanlig Lisp, og det lærer du i boka.

Hvert navn står med argumentene sine, slik du skriver dem. Ord i
*kursiv* er argumenter du bytter ut med et tall eller noe annet. Står det
`&optional` foran et argument, kan du la det være; står det `&key`, skriver
du navnet med kolon foran, som `:flip-x t`.

Står markøren på et navn i kodeeditoren (F2), viser **Ctrl-H** hva det gjør.

## Spillet ditt: init, update og draw

Et spill er tre funksjoner du skriver selv. clonsol kaller dem for deg:

| Funksjon   | Når clonsol kaller den                                  |
|------------|---------------------------------------------------------|
| `(init)`   | én gang, når spillet starter                            |
| `(update)` | 30 ganger i sekundet: flytt ting, les tastene, regn ut  |
| `(draw)`   | rett etter `update`: tegn skjermen                       |

```lisp
(defvar *x* 60)

(defun update ()
  (when (btn :right) (incf *x*)))

(defun draw ()
  (cls 1)
  (circfill *x* 64 4 10))
```

Du trenger ikke alle tre. Definerer du en av dem på nytt mens spillet går,
bruker spillet den nye med en gang.

## Skjermen og fargene

Skjermen er 128 ganger 128 punkter. *x* går fra 0 til venstre til 127 til
høyre, og *y* fra 0 øverst til 127 nederst. Det du tegner utenfor skjermen,
blir bare borte.

Fargene har nummer fra 0 til 15:

| Nr | Farge     | Nr | Farge     |
|----|-----------|----|-----------|
| 0  | svart     | 8  | rød       |
| 1  | natt      | 9  | oransje   |
| 2  | plomme    | 10 | gul       |
| 3  | skog      | 11 | grønn     |
| 4  | bark      | 12 | himmel    |
| 5  | skifer    | 13 | lavendel  |
| 6  | sølv      | 14 | rosa      |
| 7  | hvit      | 15 | fersken   |

Lar du fargen være, bruker clonsol tegnefargen, som er 7 (hvit) til du
bytter den med `color`.

## Tegne

**`(cls &optional farge)`**
Visker ut hele skjermen med *farge* (0, svart, hvis du lar den være).
Nesten hver `draw` begynner med `cls`.

**`(pset x y &optional farge)`**
Tegner ett punkt.

**`(pget x y)`**
Fargen punktet *x*, *y* har nå. Utenfor skjermen er svaret 0.

**`(line x0 y0 x1 y1 &optional farge)`**
En strek fra *x0*, *y0* til *x1*, *y1*.

**`(rect x0 y0 x1 y1 &optional farge)`**
Kanten av et rektangel med hjørner i *x0*, *y0* og *x1*, *y1*.

**`(rectfill x0 y0 x1 y1 &optional farge)`**
Et fylt rektangel. `(rectfill 0 120 127 127 3)` er en stripe gress nederst.

**`(circ x y r &optional farge)`**
Kanten av en sirkel med midten i *x*, *y* og radius *r*.

**`(circfill x y r &optional farge)`**
En fylt sirkel. `(circfill 64 64 10 10)` er en gul sol midt på skjermen.

**`(color farge)`**
Bytter tegnefargen, den som brukes når du ikke gir en farge.

**`(camera &optional x y)`**
Flytter alt du tegner etterpå *x* punkter til venstre og *y* punkter opp,
som om et kamera følger med. Brukes når banen er større enn skjermen.
`(camera)` setter kameraet tilbake, for eksempel før du skriver poengene.

**`(clip &optional x y bredde høyde)`**
Tegn bare inne i rektangelet som begynner i *x*, *y*. `(clip)` lar deg
tegne overalt igjen.

**`(pal &optional fra til)`**
Tegn fargen *fra* som fargen *til*. Slik kan samme figur ha flere farger.
`(pal)` setter alle fargene tilbake.

**`(palt &optional farge gjennomsiktig)`**
Bestemmer hvilken farge som er gjennomsiktig i figurene. Først er det
farge 0. `(palt 0 nil)` gjør svart synlig, `(palt 12 t)` gjør farge 12
gjennomsiktig. `(palt)` setter alt tilbake.

## Skrive tekst

**`(text ting x y &optional farge bredde)`**
Skriver *ting* med øverste venstre hjørne i *x*, *y*. *ting* kan være en
tekst i anførselstegn, et tall eller et symbol. Med *bredde* blir lange
linjer delt mellom ordene. Svaret er *x* rett etter teksten.

```lisp
(text "Poeng:" 2 2 7)
(text *poeng* 30 2 10)
(text (format nil "Liv: ~D" *liv*) 2 10)
```

**`(text-width ting)`**
Hvor mange punkter bred teksten blir. Fint for å sette noe midt på
skjermen: `(text "Slutt!" (- 64 (floor (text-width "Slutt!") 2)) 60)`.

## Figurer og kart

Figurene tegner du i figureditoren (**F3**). Det er 256 figurer, nummer 0
til 255, og hver er 8 ganger 8 punkter. Kartet lager du i karteditoren
(**F4**): et rutenett på 128 ganger 64 ruter, der hver rute er nummeret til
en figur. Rute 0 er tom.

**`(spr n x y &key w h flip-x flip-y)`**
Tegner figur *n* med øverste venstre hjørne i *x*, *y*. Med `:w 2 :h 2`
tegnes fire figurer som én stor (*n*, figuren til høyre og de to under).
`:flip-x t` speilvender den, så den ser til venstre; `:flip-y t` snur den
opp ned.

```lisp
(spr 1 *x* *y* :flip-x *mot-venstre*)
```

**`(sspr sx sy sb sh dx dy &key dw dh flip-x flip-y)`**
Tegner en bit av figurarket: rektangelet som begynner i punkt *sx*, *sy* og
er *sb* bredt og *sh* høyt, med øverste venstre hjørne i *dx*, *dy* på
skjermen. Med `:dw` og `:dh` blir det strukket til en annen størrelse.

**`(sget x y)`** og **`(sset x y farge)`**
Leser og endrer ett punkt i figurarket (128 ganger 128 punkter).

**`(fget n &optional flagg)`**
Hver figur har 8 flagg, nummer 0 til 7, som du setter i figureditoren.
Du bestemmer selv hva de betyr, for eksempel «fast grunn» eller «mynt».
`(fget 16 0)` er sant hvis figur 16 har flagg 0.

**`(fset n flagg &optional verdi)`**
Setter flagget: `(fset 16 0 t)` slår på flagg 0, `(fset 16 0 nil)` slår
det av.

**`(mget x y)`**
Figuren i rute *x*, *y* i kartet. Ruter teller i ruter, ikke punkter: fra
et punkt på skjermen til en rute deler du på 8, `(mget (floor x 8) (floor y 8))`.

**`(mset x y n)`**
Legger figur *n* i rute *x*, *y*. `(mset 5 3 0)` tømmer ruten, for eksempel
når en mynt er tatt.

**`(tilemap &key cx cy x y w h layer)`**
Tegner en bit av kartet: *w* ganger *h* ruter (16 ganger 16 hvis du lar
dem være, akkurat en skjerm) som begynner i rute *cx*, *cy*, med øverste
venstre hjørne i punkt *x*, *y* på skjermen. Med `:layer` tegnes bare
rutene som har de flaggene.

```lisp
(camera (- *x* 60) 0)
(tilemap :w 32 :h 16)
```

## Taster og mus

Knappene heter `:left`, `:right`, `:up`, `:down`, `:a` og `:b`.

| Knapp            | Spiller 0     | Spiller 1 |
|------------------|---------------|-----------|
| `:left` `:right` | piltastene    | S og F    |
| `:up` `:down`    | piltastene    | E og D    |
| `:a`             | Z             | Q         |
| `:b`             | X             | W         |

En spillkontroll virker også: de to første er spiller 0 og 1.

**`(btn knapp &optional spiller)`**
Sant så lenge knappen holdes nede. Bruk den til å gå og løpe.

**`(btnp knapp &optional spiller)`**
Sant i det bildet knappen trykkes ned. Holder du den nede, blir den sann
igjen etter et halvt sekund og så litt etter litt. Bruk den til å hoppe,
skyte og velge i menyer.

```lisp
(when (btn :left) (decf *x*))
(when (btnp :a) (hopp))
(when (btn :right 1) (incf *x2*))   ; spiller 1
```

**`(mouse-x)`** og **`(mouse-y)`**
Hvor musa er på skjermen, i punkter.

**`(mouse-button &optional knapp)`**
Sant mens musknappen holdes nede: 1 er venstre (det er den hvis du lar den
være), 2 er midten og 3 er høyre.

**`(mouse-buttonp &optional knapp)`**
Sant i det bildet musknappen trykkes ned, også når du bare tapper raskt på
styreflaten. Bruk den til å klikke.

```lisp
(when (mouse-buttonp) (pset (mouse-x) (mouse-y) 8))
```

## Lyd og musikk

Lyder lager du i lydeditoren (**F5**) og sanger i musikkeditoren (**F6**).
Musikk skrevet med noter (**F7**) spilles med navnet sitt, for eksempel
`(music 'stykke-1)`. Du kan også skrive lyder og sanger som Lisp, se
nedenfor.

**`(sfx lyd &key channel loop)`**
Spiller lyden *lyd*: et nummer fra 0 til 63, eller navnet fra `defsfx`.
`:loop t` spiller den om og om igjen. `:channel` velger en av de fire
kanalene (0 til 3); ellers finner clonsol en ledig. Spiller musikken på
alle fire, låner lyden en av musikkens kanaler så lenge den varer: helst
en som er stille akkurat da, ellers den siste. Musikken tar kanalen
tilbake når lyden er ferdig.

```lisp
(sfx 0)
(sfx 'hopp)
```

**`(sfx-stop &optional kanal)`**
Stopper lyden på *kanal*, eller alle lydene.

**`(music sang &key fade channels)`**
Spiller en sang: navnet fra `defsong`, eller nummeret på mønsteret den
begynner med i musikkeditoren. `:fade 1000` lar den komme gradvis over ett
sekund (1000 millisekunder). `:channels '(0 1 2)` lar musikken bruke bare
de kanalene, så den siste alltid er ledig for lydeffekter. Uten
`:channels` har musikken alle fire.

**`(music-stop &key fade)`**
Stopper musikken, eller lar den dø ut over `:fade` millisekunder.

### Lyder og sanger som Lisp

En melodi er en liste av toner. En tone er en bokstav og et tall: `c4`,
`d4`, `e4`, `f4`, `g4`, `a4`, `b4`, så `c5` en oktav høyere. `cs4` eller
`c#4` er en halv tone opp (ciss), og `eb4` en halv tone ned. `-` er en
pause.

**`(defsfx navn (valg ...) tone ...)`**
Lager lyden *navn* av tonene som står skrevet. Valgene er:

| Valg       | Hva det er                                         | Først |
|------------|----------------------------------------------------|-------|
| `:speed`   | hvor lenge hver tone varer, 1 er fortest           | 8     |
| `:wave`    | `:triangle`, `:sawtooth`, `:square`, `:pulse`, `:narrow-pulse`, `:sine` eller `:noise` | `:square` |
| `:volume`  | fra 0 (stille) til 7 (sterkest)                    | 5     |
| `:effect`  | `:none`, `:slide`, `:vibrato`, `:drop`, `:fade-in`, `:fade-out`, `:fast-arpeggio` eller `:slow-arpeggio` | `:none` |
| `:loop`    | `t` for å spille lyden om og om igjen              | `nil` |

```lisp
(defsfx hopp (:speed 2 :wave :square :effect :slide) c4 g4)
(defsfx mynt (:speed 4 :wave :pulse) e5 a5)
```

En tone kan ha sine egne valg: `(c4 :wave :sine :volume 7)`.

**`(defsong navn (valg ...) mønster ...)`**
Lager sangen *navn*. Hvert mønster er en liste med én lyd for hver kanal
som skal spille samtidig, og mønstrene spilles etter hverandre. Sangen
begynner forfra når den er ferdig, med mindre valget er `:loop nil`.

```lisp
(defsong sang () (melodi bass) (melodi2 bass))
```

**`(sound navn toner &key speed wave volume effect loop)`**
Som `defsfx`, men *toner* er en liste som regnes ut, så du kan lage
melodier med `append`, `reverse`, `mapcar` og egne funksjoner. Husk `'`
foran navnet: `(sound 'trapp (append opp ned) :speed 6)`.

**`(song navn mønstre &key loop)`**
Som `defsong`, men *mønstre* er en liste som regnes ut:
`(song 'kanon '((jakob jakob-høyt bass)))`.

**`(transpose toner halvtoner)`**
Den samme melodien flyttet opp (eller ned, med et negativt tall) så mange
halvtoner. 12 er en oktav: `(transpose '(c4 e4 g4) 12)` er `(c5 e5 g5)`.

**`(repeat-notes toner ganger)`**
Melodien spilt så mange ganger etter hverandre.

**`(sfx-code lyd)`**
`defsfx`-formen som lager en lyd du har laget i lydeditoren, så du kan
kopiere den inn i koden.

## Tid

**`(frame-count)`**
Hvor mange bilder som er tegnet siden spillet startet. Det er 30 bilder i
sekundet, så `(mod (frame-count) 30)` går fra 0 til 29 hvert sekund.

**`(seconds)`**
Hvor mange sekunder spillet har gått, som et desimaltall.

Regning, `random`, `floor`, `mod` og resten kommer fra Common Lisp og står
i boka. `(random 128)` er et tilfeldig tall fra 0 til 127.

## Spillene dine

Disse skriver du i konsollen (**F1**).

| Funksjon                         | Hva den gjør                                              |
|----------------------------------|-----------------------------------------------------------|
| `(list-carts)`                   | viser alle spillene dine                                  |
| `(new-cart "navn")`              | lager et nytt spill og åpner det                          |
| `(load-cart "navn")`             | åpner et spill                                            |
| `(save-cart)`                    | lagrer (det samme som Ctrl-S)                             |
| `(run-cart)`                     | kjører spillet fra begynnelsen (det samme som Ctrl-R)     |
| `(stop-cart)`                    | stopper spillet (det samme som Esc)                       |
| `(reload-cart)`                  | leser koden på nytt, men variablene beholder verdiene sine |
| `(reset-cart)`                   | glemmer alt spillet husker, og starter det helt på nytt   |
| `(export-cart)`                  | pakker spillet i én fil i hjemmemappen din                |
| `(import-cart "~/navn.cart")`    | pakker ut et spill fra en slik fil                        |
| `(export-web :single-file t)`    | lager én .html-fil som spiller spillet i en nettleser     |
| `(export-web)`                   | lager en mappe med spillet som nettside, til en nettside  |
| `(rename-cart "navn" "nytt")`    | gir et spill et nytt navn                                 |
| `(delete-cart "navn")`           | sletter et spill (det havner blant sikkerhetskopiene)     |
| `(restore-autosave)`             | henter fram autolagringen av spillet som er åpent         |
| `(list-backups "navn")`          | viser sikkerhetskopiene av et spill, den nyeste først     |
| `(restore-cart "navn")`          | henter tilbake et spill fra den nyeste sikkerhetskopien   |
| `(help)`                         | en kort oversikt over taster og kommandoer                |
| `(help 'spr)`                    | hva `spr` (eller en annen funksjon) gjør                  |
| `(watch '*poeng*)`               | viser verdien under spillet mens det går                  |
| `(unwatch '*poeng*)`             | slutter å vise den (`(unwatch)` fjerner alle)             |
| `(use-language :en)`             | clonsol er på engelsk fra neste gang du starter den (`:no` for norsk) |

## Bokas verktøy

Verktøyene fra boka virker i konsollen: `sdraw` tegner en liste som bokser
og piler, `dtrace` viser hvert kall til en funksjon, `step` går gjennom
koden et steg om gangen, og `ppmx` viser hva en makro blir til. `describe`,
`inspect`, `documentation`, `apropos`, `time` og `room` virker også.
