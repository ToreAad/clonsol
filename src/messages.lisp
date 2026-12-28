(in-package #:clonsol.runtime)

;;; Every text the user reads, in Norwegian (bokmål), keyed by keyword
;;; (design.md, "Language policy"). Texts are FORMAT control strings.

(defparameter *norwegian-messages*
  '(:welcome-title "clonsol ~A"
    :welcome-line-2 "Koble til med SLY på port ~D."
    :welcome-no-slynk "Slynk er slått av."
    :slynk-failed "Slynk kunne ikke lytte på port ~D (~A). Fortsetter uten."
    :console-hello "Skriv Lisp og trykk Enter. Esc bytter mellom spillet og konsollen, Ctrl-R kjører spillet. Ctrl-O, eller navnet øverst, åpner et spill fra en liste. (help) forteller hvordan alt virker."
    :welcome-first-start "Velkommen til clonsol! Eksempelspillene ligger nå blant dine egne spill: Ctrl-O viser dem i en liste, og (list-carts) i konsollen. (load-cart \"pong\") åpner ett."
    :help-text "Konsollen (F1): skriv Lisp og trykk Enter. Opp og ned henter det du skrev før. Tab fullfører et navn. Ctrl-V limer inn tekst fra andre programmer, Ctrl-L tømmer konsollen.
(help 'spr) forteller hva spr gjør, og det samme for de andre funksjonene.
Editorene: F2 kode, F3 figurer, F4 kart, F5 lyder, F6 musikk, F7 noter. Ctrl-Z angrer, Ctrl-Y gjør om igjen. Esc lukker det som er åpent i en editor (hjelpen, et søk, det du har valgt), og ellers går den tilbake til spillet.
Spillet: Ctrl-R kjører det, Esc stopper det og tar deg tilbake hit. Ctrl-S lagrer, og clonsol lagrer en sikkerhetskopi av seg selv hvert minutt.
Spillene dine: (new-cart \"navn\") lager et nytt, (load-cart \"navn\") åpner et, (list-carts) viser alle, (rename-cart \"gammelt\" \"nytt\") gir nytt navn, (delete-cart \"navn\") sletter.
Mens spillet går: (watch '*poeng*) viser verdien under spillet, (unwatch) tar bort alle.
Sikkerhetskopier: (restore-autosave) henter fram autolagringen, (list-backups \"navn\") viser kopiene, (restore-cart \"navn\") henter tilbake den nyeste (også et slettet spill).
Når noe går galt, kommer et panel med en forklaring og noen valg. Rett koden (g viser koden, Tab lar deg skrive under panelet, F1 henter fram konsollen, der du kan se på variablene i kallet), og velg «Prøv igjen», eller trykk r for å kjøre bare kallet som feilet på nytt.
I kodeeditoren: Ctrl-Enter kjører formen der markøren er, Ctrl-H viser dokumentasjon, Ctrl-Space fullfører et navn, Ctrl-D går til definisjonen, Ctrl-T slår kodetips av og på.
Klikk på et filnavn øverst (eller Ctrl-PgUp og Ctrl-PgDn) for å bytte fil. «+ Ny fil» (eller Ctrl-N) lager en ny kodefil, og et klikk på ▾ ved filen som vises, gir den nytt navn, flytter eller sletter den. Ctrl og pil til venstre eller høyre flytter et ord (med Shift velger du), Ctrl-Backspace og Ctrl-Delete sletter et ord. Dobbeltklikk velger et navn, trippelklikk en linje. Når du søker (Ctrl-F), finner Enter neste treff og Shift-Enter det før.
Alle spillfunksjonene (cls, spr, btn, sfx og de andre) står i funksjoner.md i ~~/.nix-profile/share/doc/clonsol/, med eksempler.
Bokas verktøy: sdraw, dtrace, step, ppmx, describe, inspect, documentation, apropos, time, room.
Ctrl-+ og Ctrl-- gjør skriften større og mindre, F11 gir fullskjerm."
    :no-values "; ingen verdier"
    :eval-error "Feil: ~A"
    :restart-retry "Prøv igjen"
    :restart-retry-form "Prøv igjen"
    :restart-skip-frame "Hopp over bildet"
    :restart-stop-cart "Stopp spillet"
    :restart-abort "Avbryt"
    :restart-continue "Fortsett å kjøre"
    :restart-restart-game "Start spillet helt på nytt"
    :restart-new-struct "Bruk den nye definisjonen"
    :restart-reckless-struct "Bruk den nye definisjonen som om den passet (ikke velg denne)"
    :restart-retry-call "Kall ~A på nytt (når du har definert den)"
    :restart-use-function "Kall en annen funksjon i stedet (du skriver hvilken)"
    :restart-retry-variable "Bruk ~A på nytt (når den har fått en verdi)"
    :restart-store-value "Gi ~A en verdi og bruk den (du skriver verdien)"
    :restart-use-value "Bruk en annen verdi i stedet (du skriver den)"
    :restart-return-value "La kallet gi en verdi du skriver"
    :restart-return-nothing "La kallet gi ingen verdi"
    :restart-value-prompt "Skriv verdien i konsollen og trykk Enter. Den regnes ut, så skriv ' foran et symbol eller en liste. Esc går tilbake til valgene."
    :user-interrupt "Du stoppet koden med Esc."
    :busy "Arbeider ... trykk Esc for å stoppe."
    :slow-callback "~A brukte ~,1F sekunder på ett bilde. Et bilde bør ta under 1/30 sekund."
    ;; Wrong arguments to the runtime API (item 080).
    :not-a-button "~(~S~) er ikke en knapp. Knappene er ~{~(~S~)~^, ~}."
    :not-a-player "~S er ikke en spiller. Spillerne er 0 og ~D."
    :not-a-note "~A er ikke en note. En note er en bokstav fra c til b og en oktav, som c4, med s, # eller b for halvtoner (cs4, c#4, eb4); - er en pause."
    :note-h-is-b "Noten H heter b her, som på engelsk: skriv ~A i stedet for ~A."
    :not-a-waveform "~(~S~) er ikke en bølgeform. Bølgeformene er ~{~(~S~)~^, ~}."
    :not-an-effect "~(~S~) er ikke en noteeffekt. Effektene er ~{~(~S~)~^, ~}."
    ;; Explanations of common errors, shown above the original text in the
    ;; restart panel (item 013).
    :explain-undefined-function "Funksjonen ~A finnes ikke. Er navnet stavet riktig, og er den definert med DEFUN? Hvis listen skulle være data og ikke et funksjonskall, sett en ' foran den."
    :explain-unbound-variable "Variabelen ~A har ingen verdi. Er navnet stavet riktig? Hvis du mente selve symbolet, skriv '~A."
    :explain-did-you-mean "Mente du ~{~A~^ eller ~}?"
    :explain-argument-count "~A fikk feil antall argumenter (~D)."
    :explain-argument-count-unknown "En funksjon fikk feil antall argumenter (~D)."
    :explain-lambda-list "Den skal ha argumentene ~A."
    :explain-list-expected "~A virker bare på lister, men fikk ~A. Funksjoner som FIRST, REST, CAR og CDR trenger en liste."
    :explain-type-error "Verdien ~A er ikke ~A."
    :explain-symbol-not-number "Et symbol er ikke et tall. Glemte du å regne ut verdien først, eller brukte du ' foran noe som skulle regnes ut?"
    :explain-file-missing "Filen ~A finnes ikke."
    :explain-file-error "Klarte ikke å åpne filen ~A. Kanskje mappen den skal ligge i, ikke finnes."
    :explain-file-system-error "Klarte ikke å bruke filen ~A: ~A."
    :explain-system-error "Datamaskinen kunne ikke gjøre det: ~A."
    :explain-decoding-error "Filen er ikke tekst (UTF-8), så Lisp kan ikke lese den som tekst. Kanskje det er et bilde, en lyd eller et program?"
    :errno-no-space "disken er full" :errno-access "du har ikke lov til å bruke den filen eller mappen"
    :errno-read-only "disken kan bare leses, ikke skrives på" :errno-directory "det er en mappe, ikke en fil"
    :errno-missing "filen eller mappen finnes ikke" :errno-other "systemet svarte «~A»"
    :explain-file-hint "Et filnavn uten mappe, som \"~A\", leser og skriver i mappen ~A."
    :explain-package-lock "Navnet ~A hører til ~A og kan ikke defineres på nytt. Gi din egen funksjon et annet navn, for eksempel ~A. Ikke velg å se bort fra låsen eller låse opp pakken: da endrer du ~2:*~A for hele clonsol."
    :explain-struct-redefinition "Du har endret (defstruct ~A ...), så strukturen har andre felter enn før. Velg «Bruk den nye definisjonen». Verdier som ble laget med den gamle definisjonen, kan ikke brukes etterpå, så lag nye, for eksempel med (init), eller start spillet helt på nytt med (reset-cart). Ikke velg «som om den passet»: da leser funksjonene feil felter i verdiene."
    :explain-old-structure "Denne ~A ble laget før du endret defstruct-en, og kan ikke brukes lenger.~@[ Den ligger i ~A.~] Lag en ny med den nye definisjonen, for eksempel med (init), eller start spillet helt på nytt."
    :explain-struct-redefinition-cart "Du har endret (defstruct ~A ...), så strukturen har andre felter enn før, og verdiene spillet allerede har laget, passer ikke med den nye. Velg «Start spillet helt på nytt»: da glemmer spillet alt det husker og lager nye verdier med den nye definisjonen. Ikke velg «som om den passet»: da leser funksjonene feil felter i verdiene."
    :explain-old-structure-cart "Denne ~A ble laget før du endret defstruct-en, og kan ikke brukes lenger.~@[ Den ligger i ~A.~] Velg «Start spillet helt på nytt», så lager spillet nye verdier med den nye definisjonen."
    :explain-package-lock-other "Dette ville endret ~A, som er låst. Velg Avbryt."
    :explain-division-by-zero "Du delte på null, og det går ikke. Sjekk tallet du deler på."
    :explain-reader-error "Lisp klarte ikke å lese teksten. Sjekk at parentesene står riktig: hver ( trenger sin ), og hver \" trenger en \" til."
    :explain-reader-package "Pakken ~(~A~) finnes ikke. Et kolon i et navn, som i ~:*~(~A~):navn, betyr «navnet i pakken ~:*~(~A~)». Ta bort kolonet hvis du bare ville skrive et navn."
    :explain-stack-exhausted "Stakken ble full: en funksjon kalte seg selv om og om igjen uten å stoppe. En rekursiv funksjon trenger et tilfelle som svarer uten å kalle seg selv, og argumentet må komme nærmere det tilfellet for hvert kall."
    :explain-heap-exhausted "Minnet ble fullt. Kanskje en liste vokser uten å stoppe, eller noe er altfor stort."
    :explain-user-interrupt "Koden ble stoppet midt i arbeidet. Velg «Fortsett å kjøre» for å la den fortsette, eller stopp den."
    :explain-read-interrupt "Koden ventet på at du skulle skrive en linje i konsollen (med READ-LINE, READ eller Y-OR-N-P). Velg «Fortsett å kjøre» for å skrive linjen og trykke Enter, eller stopp koden."
    :explain-index "Indeksen ~A er utenfor: det er ~D elementer, så indeksen må være fra 0 til ~D. Det første elementet har indeks 0, så det siste har én mindre enn antallet."
    :explain-index-empty "Indeksen ~A er utenfor: det er ingen elementer, så det finnes ingen indeks å bruke."
    :explain-bounding-indices "Start ~D~@[ og slutt ~D~] passer ikke til en sekvens med ~D elementer. Start og slutt må være fra 0 til ~:*~D, og start kan ikke være større enn slutt."
    :explain-parse-integer "PARSE-INTEGER fant ikke et heltall i teksten. Teksten må bare ha sifre, kanskje med - foran, som \"42\" eller \"-7\". Med :junk-allowed t gir den NIL i stedet for en feil."
    :explain-end-of-file "Det var ikke mer å lese i ~A. READ-LINE og READ gir en feil når de kommer til slutten; (read-line s nil) gir NIL der i stedet, så løkken kan stoppe når den får NIL."
    :explain-the-file "filen ~A" :explain-the-text "teksten"
    :note-undefined-function "~:[Koden~;~:*~A~] kaller ~A, som ikke er definert ennå."
    :note-undefined-variable "~:[Koden~;~:*~A~] bruker variabelen ~A, som ikke er definert ennå."
    :note-warning "Kompilatoren ser at ~:[koden~;~:*~A~] trolig gir en feil når den kjøres:"
    :note-style-warning "Kompilatoren har en merknad om ~:[koden~;~:*~A~]:"
    :note-in-file "I ~A: ~A"
    :type-natural "et heltall som ikke er negativt" :type-integer-range "et heltall fra ~D til ~D"
    :type-number "et tall" :type-integer "et heltall" :type-list "en liste" :type-cons "en ikke-tom liste"
    :type-string "en tekst" :type-symbol "et symbol" :type-character "et tegn"
    :type-function "en funksjon" :type-sequence "en sekvens (liste, vektor eller tekst)"
    :type-vector "en vektor" :type-string-designator "en tekst eller et symbol" :type-array "en tabell" :type-other "av typen ~A"
    :inspect-heading "Inspektør (nivå ~D)"
    :inspect-help "Piltaster og Enter: gå inn i en del. Backspace: tilbake. s: gi delen en ny verdi. x: regn ut noe med *inspected*, i: se på svaret. e: en liste som elementer eller cons-celler. PageDown og PageUp: flere deler. Esc: lukk."
    :inspect-cannot-set "~A kan ikke endres her."
    :inspect-was-set "~A er nå ~A."
    :inspect-result "⇒ ~A   (i viser svaret)"
    :inspect-set-prompt "Ny verdi for ~A: "
    :inspect-eval-prompt "Regn ut (*inspected* er verdien du ser på): "
    :inspect-unreadable-form "Klarte ikke å lese det du skrev. Sjekk parentesene."
    :inspect-abandoned "Utregningen ble avbrutt."
    :inspect-list "En liste med ~D elementer"
    :watch-unreadable "(kan ikke leses her)"
    :watch-too-slow "(tok for lang tid, så den vises ikke mer: watch den på nytt)"
    :watch-error "(feil: ~A)"
    :inspect-after "… og ~D til (PageDown viser de neste)"
    :inspect-before "… ~D før disse (PageUp viser de forrige)"
    :inspect-cons "En cons-celle: ~A"
    :inspect-symbol "Symbolet ~A"
    :inspect-name "navn" :inspect-package "pakke" :inspect-value "verdi" :inspect-function "funksjon"
    :inspect-plist "egenskapsliste" :inspect-no-value "(ingen verdi)" :inspect-no-function "(ingen funksjon)"
    :inspect-hash-table "En hashtabell med ~D elementer (test ~(~A~))"
    :inspect-vector "En vektor med ~D elementer"
    :inspect-string "En tekst med ~D tegn"
    :inspect-structure "En struktur av typen ~A"
    :inspect-instance "Et objekt av klassen ~A"
    :inspect-array "En tabell med ~A celler"
    :inspect-function-title "Funksjonen ~A"
    :inspect-anonymous "uten navn (en lambda)"
    :inspect-arguments "argumenter" :inspect-no-arguments "(ingen argumenter)"
    :inspect-closed-over "verdi den husker ~D"
    :inspect-integer "Et heltall" :inspect-ratio "En brøk: ~D delt på ~D"
    :inspect-float "Et desimaltall" :inspect-number "Et tall"
    :inspect-character "Tegnet ~A (tegnkode ~D)"
    :inspect-other "En verdi av typen ~A"
    :inspect-unreadable "(kan ikke leses)"
    :tab-console "Konsoll" :tab-code "Kode" :tab-sprites "Figurer" :tab-map "Kart"
    :tab-sfx "Lyder" :tab-music "Musikk" :tab-score "Noter" :run-button "Kjør"
    :undo-button "Angre" :redo-button "Gjør om" :save-button "Lagre" :stop-game-button "■ Stopp"
    :web-started "Åpne denne lenken i nettleseren på telefonen (på samme nett), eller skann koden under. Lenken er hemmelig: den som har den, kan endre spillet. (web-stop) stopper.
~A"
    :web-started-proxied "Åpne denne lenken i nettleseren på telefonen, eller skann koden under. Lenken er hemmelig: den som har den, kan endre spillet. (web-stop) stopper.
~A"
    :web-started-owner "Åpne denne lenken i nettleseren på telefonen (med Tailscale), eller skann koden under. Bare du, logget inn i Tailscale, kommer inn. (web-stop) stopper.
~A"
    :web-not-owner "Editorene her er bare for den som eier maskinen i Tailscale."
    :web-no-token "Lenken mangler nøkkelen. Bruk hele lenken som står i konsollen i clonsol."
    :web-already "Nettleservisningen går allerede: ~A"
    :web-stopped "Nettleservisningen er stoppet."
    :web-port-taken "Kunne ikke lytte på port ~D (~A)."
    :web-pick-editor "Velg en editor øverst. Konsollen og koden kan ikke brukes fra telefonen."
    :web-held "Maskinen venter på et svar i vinduet. Telefonen kan brukes igjen når det er gitt."
    :web-connecting "Kobler til clonsol …"
    :web-lost "Mistet forbindelsen til clonsol. Prøver igjen …"
    :web-sound-choices "Lyd på telefonen og maskinen/Lyd bare på telefonen/Lyd bare på maskinen"
    :web-button-names "Knapper/Tastatur/Større tekst/Mindre tekst"
    :player-error-load "Spillet kunne ikke startes:"
    :web-player-missing "Fant ikke nettsidespilleren. Den følger med clonsol når clonsol er installert med Nix (CLONSOL_WEB_PLAYER_DIR peker på den)."
    :web-export-byline "av ~A"
    :web-export-loading "Laster …"
    :web-export-licenses "Lisenser" :web-export-close "Lukk" :licenses-file "LISENSER"
    :web-export-start "Trykk på en tast eller her for å starte"
    :web-export-unsaved "Spillet har endringer som ikke er lagret. Nettsiden får spillet slik det er lagret; trykk Ctrl-S først om du vil ha med endringene."
    :web-exported "Nettsiden er laget: ~A"
    :player-error-callback "Feil i ~A:"
    :player-no-name "Fant ikke navnet på spillet i første linje av .cart-filen."
    :undone "Angret «~A». Ctrl-Y gjør det om igjen." :redone "Gjorde om «~A»."
    :nothing-to-undo "Det er ingenting å angre." :nothing-to-redo "Det er ingenting å gjøre om."
    :editor-help-common "Ctrl-Z eller ↩       angrer det siste du gjorde (så mange ganger du vil)
Ctrl-Y eller ↪       gjør om det du angret (også Ctrl-Shift-Z)
Ctrl-S               lagrer spillet
F1 til F7            bytter mellom konsollen og editorene
Ctrl-R eller ▶       kjører spillet
Ctrl-O               viser spillene dine, så du kan åpne et annet eller lage et nytt
F12 eller ?          viser tastene (? der den ikke skrives)
Esc                  lukker det som er åpent (denne hjelpen, et søk, et navn du skriver,
                     det du har valgt); er ingenting åpent, går Esc tilbake til spillet"
    :code-help "Tastene i kodeeditoren (F12 eller Esc lukker)
Ctrl-Enter           regner ut formen der markøren står, og viser svaret ved den;
                     har du valgt noe, regnes bare det ut. Det koden skriver ut,
                     vises under koden, eller i konsollen ved siden av
Ctrl-Shift-Enter     regner ut hele filen
Ctrl-I               rykker inn formen der markøren står
Ctrl-mellomrom       fullfører navnet du skriver
Ctrl-H               viser hva funksjonen der markøren står, gjør
Ctrl-D               går til der funksjonen er definert
Ctrl-F               søker (Enter finner neste, Shift-Enter det før)
Ctrl-T               slår kodetipsene av og på
Ctrl-A               velger alt
Ctrl-C, Ctrl-X, Ctrl-V  kopierer, klipper ut og limer inn (også fra andre programmer)
Ctrl-PageUp og Ctrl-PageDown  bytter fil; et klikk på filnavnet øverst gjør det samme
Ctrl-N               lager en ny kodefil, som «+ Ny fil» etter filnavnene
▾ ved filnavnet      klikk for å gi filen nytt navn, flytte den eller slette den;
                     filene lastes i rekkefølgen de står i, fra venstre
Ctrl-venstre og Ctrl-høyre  flytter et ord (med Shift velger du)
Ctrl-Backspace og Ctrl-Delete  sletter et ord
Ctrl-Home og Ctrl-End  går til begynnelsen og slutten av filen
dobbeltklikk         velger et navn; trippelklikk velger en linje
Ctrl-S               lagrer, og Ctrl-R kjører spillet
F9 og F10            i et bredt vindu: kjører spillet ved siden av koden (og stopper det),
                     og kjører ett bilde av det
F8                   gir tastene til konsollen, spillet eller koden; et klikk gjør det samme"
    :console-help "Tastene i konsollen (F12 eller Esc lukker)
Enter                regner ut det du har skrevet, når parentesene går opp
Opp og ned           henter fram det du skrev før
Tab og Ctrl-mellomrom fullfører navnet du skriver
PageUp og PageDown   blar i det som står over
Ctrl-V               limer inn tekst fra andre programmer
Ctrl-L               tømmer konsollen (det du skriver, blir stående)
(help)               forteller hvordan alt virker, (help 'spr) hva spr gjør"
    :sprite-help "Tastene i figureditoren (? eller Esc lukker)
p f l r c i s        blyant, fyll, linje, rektangel, sirkel, pipette, velg
musa                 tegner med verktøyet; klikk i paletten for å velge farge
arket                alle figurene, 16 på hver rad som i spillet: klikk for å
                     tegne en; bla med hjulet, ved å dra eller i stolpen
rutene               farge 0, som er gjennomsiktig i spillet
Rutenett             linjer mellom punktene
pilene               figuren ved siden av
høyre museknapp      tar fargen under musa, med hvilket verktøy som helst
Shift                fyller rektangelet eller sirkelen (som «Fylt»)
h og v               speiler sidelengs og opp-ned (det valgte, eller hele figuren)
t                    snur en kvart runde
Shift og pilene      skyver pikslene
Ctrl-C               kopierer det valgte, eller hele figuren
Ctrl-X               klipper ut: kopierer og tømmer
Ctrl-V               limer inn: trykk der det skal stå (har du valgt noe, havner det der)
Delete               tømmer det valgte, eller hele figuren
knappene             gjør det samme som tastene, så du kan bruke pekepenn"
    :map-help "Tastene i karteditoren (? eller Esc lukker)
p e f i s            plasser, viskelær, fyll, pipette, velg
musa                 bruker verktøyet; klikk i figurene til høyre for å velge figur
dra i figurene       velger flere, som «Plasser» legger ut på en gang (et stempel);
                     drar du med «Plasser», legges de ut ved siden av hverandre
dra med pipetten     tar en bit av kartet som stempel
høyre museknapp      visker ut med «Plasser» og viskelæret, flytter kartet ellers
midtre museknapp     flytter kartet når du drar (det gjør også mellomrom og
                     venstre knapp, og to fingre på telefonen)
stolpene             viser hvor i kartet du er; dra i dem for å flytte deg
pilene               flytter kartet (med Shift: 8 ruter om gangen)
musehjulet           flytter kartet opp og ned, med Shift sidelengs, med Ctrl
                     zoomer det
g                    rutenett av og på
Skjermer             en linje for hver 16. rute: så mye viser én skjerm
Ctrl-C og Ctrl-V     kopierer det valgte og gjør det til stempelet, som du legger ut
                     der du trykker
Ctrl-X               klipper ut: kopierer og tømmer det valgte
Delete               tømmer det valgte"
    :sfx-help "Tastene i lydeditoren (? eller Esc lukker)
Z til M              pianotastene fra C og oppover (S D G H J er de svarte)
Q til I              oktaven over (2 3 5 6 7 er de svarte)
PgUp og PgDn         oktaven pianotastene spiller i
mellomrom            spiller lyden (og stopper den)
Tab                  bytter mellom søyler og tabell
venstre og høyre     forrige og neste tone (i tabellen: kolonne)
opp og ned           tonen opp og ned (i tabellen: forrige og neste tone)
Home og End          første tone, og rett etter den siste
0 til 9              i tabellen: skriver tallet i kolonnen
Delete               sletter tonen (Backspace: tonen før)
Ctrl-venstre/høyre   forrige og neste lyd
Ctrl-C og Ctrl-V     kopierer og limer inn hele lyden
listen til venstre   spillets lyder; trykk på en for å åpne den
Alle ▾               viser alle de 64 lydene, også de tomme
musa                 tegner søylene: tone, styrke, bølgeform og effekt;
                     fargen er bølgeformen (se knappene), linjene er hver C
pianoet nederst      skriver tonen; dra langs det for å høre uten å skrive
knappene             gjør det samme som tastene, så du kan bruke pekepenn"
    :music-help "Tastene i musikkeditoren (? eller Esc lukker)
venstre og høyre     forrige og neste mønster
opp og ned           forrige og neste kanal
PgUp og PgDn         lyden i kanalen opp og ned
Delete               tar lyden ut av kanalen
Enter                åpner lyden i lydeditoren
mellomrom            spiller musikken fra mønsteret (og stopper den)
m og o               demper kanalen, spiller bare kanalen (solo)
f                    følger musikken mens den spilles
l, e og x            mønsteret starter løkka, slutter løkka, stopper musikken
Ctrl-C og Ctrl-V     kopierer og limer inn mønsteret
Alle ▾               viser alle de 64 lydene; trykk på en for å legge
                     den i kanalen og høre den
lista med lyder      trykk på en lyd for å høre den, og dra den til kanalen
                     som skal spille den (lista vises i et bredt vindu)
musa                 velger mønster øverst og kanal under;
                     knappene gjør det samme som tastene"
    :tool-pencil "Blyant" :tool-fill "Fyll" :tool-line "Linje" :tool-rectangle "Rektangel"
    :tool-circle "Sirkel" :tool-picker "Pipette" :tool-select "Velg" :tool-move "Flytt"
    :tool-tooltip "~A (tast ~A)"
    :flag-tooltip "Flagg ~D for figuren"
    :tool-place "Plasser" :tool-erase "Viskelær"
    :change-cut "klipp ut" :change-newline "ny linje" :change-delete "slett" :change-type "skriv"
    :not-found "Fant ikke «~A»."
    :saved "Lagret ~A."
    :save-failed "Klarte ikke å lagre. ~A Det du har endret, er ikke borte: prøv Ctrl-S igjen når feilen er rettet."
    :write-failed "Klarte ikke å skrive ~A. ~A Ingenting er tapt: endringene er fortsatt her, så prøv å lagre igjen når feilen er rettet."
    :export-not-cart "~A slutter ikke på .cart. Gi filen et navn som «mitt-spill.cart»."
    :export-into-cart "~A ligger blant spillenes egne filer, og der kan ikke clonsol legge en .cart-fil. Skriv bare et navn, som «mitt-spill.cart», så havner den i hjemmemappen din."
    :search-prompt "Søk: ~A   (Enter finner neste, Shift-Enter forrige, Esc eller Ctrl-F avslutter)"
    :code-status "~A   pakke ~A   linje ~D, kolonne ~D   F12 viser tastene"
    :scratch "kladd"
    :code-tab-previous " ‹ " :code-tab-next " › "
    :beside-console-label "Konsoll"
    :beside-play-tooltip "Kjør spillet her, ved siden av koden, eller ta en pause (F9)"
    :beside-step-tooltip "Kjør ett bilde av spillet og stopp der (F10)"
    :beside-restart-tooltip "Start spillet på nytt her, med koden slik den er nå"
    :beside-full-tooltip "Spill i hele vinduet (Esc går tilbake hit)"
    :beside-playing "Esc: pause" :beside-running "Klikk for å spille" :beside-paused "Pause"
    :beside-not-started "Trykk ▶ eller F9"
    :code-tab-new " + Ny fil " :code-tab-new-short " + "
    :code-scratch-row "Kladd: ingen spill er åpent, så det du skriver her, blir ikke lagret. Ctrl-O åpner eller lager et spill."
    :file-naming-new "Ny fil: ~A_"
    :file-naming-rename "Nytt navn på ~A: ~A_"
    :file-naming-help "Skriv navnet og trykk Enter. Små bokstaver, tall og bindestrek; .lisp kommer av seg selv. Esc avbryter."
    :file-bad-name "Det kan ikke være navnet på en fil. Bruk små bokstaver, tall og bindestrek, og begynn med en bokstav."
    :file-reserved "~A er en av spillets egne filer. Velg et annet navn."
    :file-exists "Spillet har allerede en fil som heter ~A."
    :file-on-disk "Det ligger allerede en fil som heter ~A i spillets mappe. Velg et annet navn."
    :file-added "Laget ~A. Filene lastes i rekkefølgen de står i, fra venstre."
    :file-renamed "~A heter nå ~A."
    :file-moved "Flyttet ~A. Filene lastes i rekkefølgen de står i, fra venstre."
    :file-deleted "Tok ~A ut av spillet. Ctrl-Z henter den tilbake."
    :change-delete-file "slett ~A"
    :file-menu-rename "Gi nytt navn" :file-menu-left "◂ Flytt til venstre" :file-menu-right "▸ Flytt til høyre"
    :file-menu-delete "Slett filen" :file-menu-new "+ Ny fil"
    :file-menu-status "Velg med pilene og Enter, eller klikk. Esc lukker."
    :change-indent "rykk inn"
    :no-completions "Ingen navn begynner med «~A»."
    :completions "~{~A~^  ~}"
    :no-symbol "Markøren står ikke på et navn."
    :no-documentation "~A har ingen dokumentasjon."
    :help-bad-topic "~A er ikke et navn. Gi help navnet på en funksjon, med ' foran, som (help 'spr), eller som tekst, som (help \"spr\"). (help) alene forteller hvordan alt virker."
    :no-definition "Fant ikke hvor dette er definert i spillets kode."
    :eval-aborted "⇒ avbrutt"
    :selection-not-whole "Det du har valgt, er ikke hele former: en parentes eller et anførselstegn mangler. Velg hele formen, eller ta bort valget, så regner Ctrl-Enter ut formen markøren står i."
    :code-output-title "Dette skrev koden (det står i konsollen også, F1). Esc lukker."
    :code-output-more "Dette skrev koden: de siste linjene, ~D til står i konsollen (F1). Esc lukker."
    :problem-extra-paren "Linje ~D har en ) for mye."
    :problem-open-paren "( på linje ~D, kolonne ~D blir aldri lukket."
    :problem-open-string "Teksten som starter på linje ~D, kolonne ~D, mangler en \" på slutten."
    :problem-open-comment "Kommentaren #| som starter på linje ~D, kolonne ~D, mangler |# på slutten."
    :zoom-label "Zoom" :grid-label "Rutenett" :flags-label "Flagg"
    :zoom-tooltip "Hvor stort kartet vises (eller Ctrl og musehjulet)"
    :map-button-copy "Kopier" :map-button-copy-tooltip "Kopierer det valgte (Ctrl-C)"
    :map-button-cut "Klipp ut" :map-button-cut-tooltip "Kopierer det valgte og tømmer det (Ctrl-X)"
    :map-button-paste "Lim inn" :map-button-paste-tooltip "Det kopierte blir stempelet: trykk der det skal stå (Ctrl-V)"
    :stamp-status "stempel ~D×~D"
    :screens-label "Skjermer" :screens-tooltip "En tydeligere linje for hver 16. rute: så mye viser én skjerm i spillet"
    :flags-overlay-tooltip "Vis figurenes flagg som prikker, for å sjekke kollisjonslag"
    :map-overview-label "Hele kartet" :map-overview-tooltip "Trykk der du vil se kartet; rammen er det du ser nå"
    :map-status "Kart fra ~D,~D   figur ~D   ~A"
    :map-hover "musa: rute ~D,~D, figur ~D"
    :map-status-end "? viser tastene"
    :console-status "Konsollen   pakke ~A   F12 viser tastene"
    :sheet-label "Alle figurene" :tiles-label "Ved siden av hverandre"
    :tiles-tooltip "Figuren ved siden av seg selv: slik ser den ut i et kart"
    :block-label "Blokk" :block-tooltip "Hvor mange figurer i bredde og høyde som vises"
    :sprite-status "Figur ~D   ~A   farge ~D~@[   ~A~]   ? viser tastene"
    :pixel-hover "x ~D, y ~D, farge ~D" :sprite-hover "pekeren på figur ~D"
    :pixel-grid-tooltip "Linjer mellom punktene, når de er store nok til å se dem"
    :filled-label "Fylt" :filled-tooltip "Rektangler og sirkler blir fylt (eller hold Shift)"
    :sprite-button-flip-h "←→ Speil" :sprite-button-flip-h-tooltip "Speiler sidelengs (tast h)"
    :sprite-button-flip-v "↑↓ Speil" :sprite-button-flip-v-tooltip "Speiler opp-ned (tast v)"
    :sprite-button-turn "Snu" :sprite-button-turn-tooltip "Snur en kvart runde med klokka (tast t)"
    :sprite-button-copy "Kopier" :sprite-button-copy-tooltip "Kopierer det valgte, eller hele figuren (Ctrl-C)"
    :sprite-button-cut "Klipp ut" :sprite-button-cut-tooltip "Kopierer det valgte og tømmer det (Ctrl-X)"
    :sprite-button-paste "Lim inn" :sprite-button-paste-tooltip "Limer inn der du trykker etterpå (Ctrl-V)"
    :sprite-button-empty "Tøm" :sprite-button-empty-tooltip "Gjør det valgte, eller hele figuren, til farge 0 (Delete)"
    :paste-hint "trykk der det skal limes inn, Esc lar være"
    :change-flag "flagg" :change-paste "lim inn" :change-move "flytt" :change-shift "skyv"
    :change-flip "speil" :change-rotate "snu"
    :sfx-label "Lyd" :speed-label "Fart" :loop-start-label "Løkke fra" :loop-end-label "til"
    :octave-label "Oktav" :volume-label "Styrke"
    :speed-tooltip "Tikk per tone (120 tikk i sekundet): lavere er raskere"
    :loop-tooltip "Tonene fra og med «fra» til (men ikke med) «til» spilles om igjen"
    :octave-tooltip "Oktaven pianotastene spiller i (PgUp og PgDn)"
    :play-button "▶ Spill" :stop-button "■ Stopp"
    :play-tooltip "Spill lyden om og om igjen mens du endrer den (mellomrom)"
    :view-bars "Søyler" :view-tracker "Tabell" :view-tooltip "Bytt mellom søyler og tabell (Tab)"
    :wave-names "trekant/sagtann/firkant/puls/smal puls/sinus/støy"
    :effect-names "ingen/gli/vibrato/fall/inn/ut/rask arp/treg arp"
    :change-speed "fart" :change-loop "løkke" :change-note "tone" :change-sound "toneinnstilling"
    :sfx-status "Lyd ~D~@[ «~A»~]   tone ~D, lengde ~D~@[   ~A~]   ? viser tastene"
    :sfx-hover "musa: tone ~D: ~A, ~A, styrke ~D, effekt ~A" :sfx-hover-rest "musa: tone ~D: pause"
    :sfx-band-names "Tone/Styrke/Bølge/Effekt"
    :effect-short-names "/gli/vib/fall/inn/ut/rask/treg"
    :sfx-empty-hint "Lyden er tom. Tegn tonene her med musa, eller spill dem på pianoet eller tastene Z til M.
Trykk så ~A for å høre den. «~A» viser hvilke av de 64 lydene som finnes."
    :new-sound "Ny lyd" :new-sound-tooltip "Begynn på en ny lyd, på det første ledige nummeret" :empty-sound "tom"
    :overview-button "Alle ▾" :overview-tooltip "Se alle de 64 lydene, og velg en"
    :sfx-overview-status "Trykk på lyden du vil åpne. Esc lukker."
    :song-label "Sangen" :music-list-tooltip "Trykk på en lyd for å høre den; dra den til en kanal for å bruke den"
    :drop-sound-here "Dra en lyd hit" :no-sound-here "ingen lyd"
    :music-overview-status "Trykk på lyden kanal ~D skal spille. Esc lukker."
    :pattern-label "Mønster" :channel-label "Kanal ~D:" :no-sfx "ingen" :slot-sfx "lyd ~D"
    :mute-label "Demp" :solo-label "Solo" :follow-label "Følg"
    :follow-tooltip "Vis mønsteret som spilles mens musikken går (f)"
    :music-play-tooltip "Spill sangen fra dette mønsteret (mellomrom)"
    :flag-loop-start "|: start" :flag-loop-end ":| slutt" :flag-stop "stopp"
    :pattern-flag-tooltip "Etter et «:| slutt»-mønster går sangen tilbake til nærmeste «|: start»; etter «stopp» slutter den"
    :change-slot "lyd i kanal" :change-pattern-flag "mønsterflagg"
    :empty-pattern "Mønster ~D er tomt: velg en lyd i en av kanalene først."
:flags-label "Flagg" :wave-label "Bølgeform" :effect-label "Effekt"
    :score-default-name "stykke-~D"
    :key-major "~A-dur"
    :major-keys "Ces Ges Des Ass Ess B F C G D A E H Fiss Ciss"
    :note-letters "c d e f g a h"
    :note-b-flat "b" :note-sharp "~Aiss" :note-flat "~Aess" :note-flat-vowel "~Ass"
    :score-label "Stykke" :score-new "Nytt stykke" :score-delete "Slett stykke"
    :score-new-tooltip "Begynn på et nytt stykke; spillet spiller det med (music 'stykke-N)"
    :score-delete-tooltip "Fjern dette stykket og lydene og mønstrene det har laget (kan angres)"
    :score-loop "Gjenta" :score-loop-tooltip "Spill stykket fra starten igjen når det er ferdig"
    :score-play-tooltip "Spill stykket fra takten markøren står i (mellomrom)"
    :score-follow-tooltip "Vis takten som spilles mens stykket går"
    :tempo-label "Tempo" :tempo-tooltip "Fjerdedelsnoter i minuttet"
    :key-label "Tonart" :key-tooltip "Fortegnene: bokstavtastene gir notene tonartens kryss og b-er"
    :time-label "Takt" :time-tooltip "Taktarten; takter som blir for lange, kuttes på slutten"
    :score-add-part "+ Instrument"
    :score-add-part-tooltip "Legg til en notelinje med et nytt instrument (opptil fire); klikk på et instrumentnavn for å bytte eller fjerne det"
    :score-parts-full "Et stykke kan ha fire instrumenter, ett for hver lydkanal. Klikk på navnet til et av dem for å bytte instrument eller fjerne det."
    :staff-menu-title "Notelinje ~D" :staff-menu-new-title "Hvilket instrument?"
    :staff-menu-instrument "Instrument" :staff-menu-clef "Nøkkel" :staff-menu-remove "Fjern notelinjen"
    :staff-menu-status "Velg instrument og nøkkel med pilene og Enter, eller klikk. Esc lukker."
    :dynamic-tooltip "Hvor sterkt notelinjen spiller, fra ppp til ff"
    :length-tooltip "~A: så lange blir notene du skriver, og noten du har tatt tak i (tast ~A)"
    :dot-tooltip "Punkterte noter er halvparten lengre (tast .)"
    :instrument-flute "Fløyte" :instrument-clarinet "Klarinett" :instrument-oboe "Obo"
    :instrument-trumpet "Trompet" :instrument-violin "Fiolin" :instrument-bass "Bass"
    :instrument-drum "Tromme"
    :clef-treble "G-nøkkel" :clef-bass "F-nøkkel"
    :score-more "Mer" :score-more-tooltip "Vis eller skjul resten: navn, tonart, taktart, styrke, takter, kopier og lim inn"
    :score-tool-write "Skriv" :score-tool-write-tooltip "Blyant: klikk på notelinjene for å skrive en note, og dra den opp eller ned"
    :score-tool-erase "Visk" :score-tool-erase-tooltip "Viskelær: klikk på en note, eller dra over flere, for å ta dem bort"
    :score-tool-select "Velg" :score-tool-select-tooltip "Velg: dra langs notelinjene for å velge noter du vil flytte, kopiere eller slette"
    :score-tool-write-hint "Klikk på notelinjene eller pianoet for å skrive."
    :score-tool-erase-hint "Viskelær: klikk på en note for å ta den bort."
    :score-tool-select-hint "Velg: dra langs notelinjene for å velge noter."
    :piano-letters "cdefgah"
    :score-empty-hint "Klikk på notelinjene for å skrive en note, og dra den opp eller ned.
Du kan også trykke på pianoet, eller på tastene c d e f g a h.
Bildene av notene over velger hvor lang noten blir. ▶ Spill spiller det du har skrevet."
    :sfx-button-delete "Slett" :sfx-button-delete-tooltip "Gjør noten ved markøren til en pause (Delete)"
    :sfx-button-backspace "◂ Slett" :sfx-button-backspace-tooltip "Slett noten før markøren (Backspace)"
    :sfx-button-copy "Kopier" :sfx-button-copy-tooltip "Kopier hele lyden (Ctrl-C)"
    :sfx-button-paste "Lim inn" :sfx-button-paste-tooltip "Lim inn lyden du kopierte, over denne (Ctrl-V)"
    :music-button-open "Åpne lyd" :music-button-open-tooltip "Vis kanalens lyd i lydeditoren (Enter)"
    :music-button-empty "Tøm" :music-button-empty-tooltip "Ta lyden bort fra kanalen (Delete)"
    :music-button-copy "Kopier" :music-button-copy-tooltip "Kopier mønsteret (Ctrl-C)"
    :music-button-paste "Lim inn" :music-button-paste-tooltip "Lim inn mønsteret du kopierte, over dette (Ctrl-V)"
    :score-button-rest "Pause" :score-button-rest-tooltip "Skriv en pause (tast 0)"
    :score-button-tie "Bind" :score-button-tie-tooltip "Bind noten til den neste, eller løs den (tast t)"
    :score-button-sharp "♯" :score-button-sharp-tooltip "En halvtone opp (tast +)"
    :score-button-flat "♭" :score-button-flat-tooltip "En halvtone ned (tast -)"
    :score-button-up "▲" :score-button-up-tooltip "Ett trinn opp (pil opp)"
    :score-button-down "▼" :score-button-down-tooltip "Ett trinn ned (pil ned)"
    :score-button-octave-up "Okt ▲" :score-button-octave-up-tooltip "En oktav opp (Ctrl og pil opp)"
    :score-button-octave-down "Okt ▼" :score-button-octave-down-tooltip "En oktav ned (Ctrl og pil ned)"
    :score-button-left "◂" :score-button-left-tooltip "Forrige note (pil venstre)"
    :score-button-right "▸" :score-button-right-tooltip "Neste note (pil høyre)"
    :score-button-delete "Slett" :score-button-delete-tooltip "Gjør noten til en pause (Delete)"
    :score-button-insert-bar "+ Takt" :score-button-insert-bar-tooltip "Sett inn en tom takt før markøren (Insert)"
    :score-button-delete-bar "- Takt" :score-button-delete-bar-tooltip "Ta bort takten markøren står i (Ctrl-Delete)"
    :score-button-copy "Kopier" :score-button-copy-tooltip "Kopier det som er valgt, eller takten (Ctrl-C)"
    :score-button-cut "Klipp" :score-button-cut-tooltip "Klipp ut det som er valgt (Ctrl-X)"
    :score-button-paste "Lim inn" :score-button-paste-tooltip "Lim inn det du kopierte, fra markøren (Ctrl-V)"
    :note-length-names "helnote/halvnote/fjerdedelsnote/åttendelsnote/sekstendelsnote"
    :score-status "~A, takt ~D, slag ~A: ~A"
    :score-game "I spillet: (music '~A)"
    :dotted "punktert ~A"
    :score-pause "pause" :score-tied "bundet til neste"
    :score-sfx-full "Det er ikke plass til alle lydene notene trenger (det er bare 64). Gjør stykket kortere, eller slett lyder du ikke bruker."
    :score-patterns-full "Det er ikke plass til alle mønstrene notene trenger (det er bare 64). Gjør stykket kortere, eller slett mønstre du ikke bruker."
    :change-score "noter"
    :score-rename "Navn" :score-rename-tooltip "Gi stykket et nytt navn (det er navnet spillet bruker i music)"
    :score-naming "Nytt navn på stykket: ~A_   (Enter lagrer, Esc eller «Navn» igjen avbryter)"
    :score-bad-name "«~A» kan ikke være et navn: bruk små bokstaver, tall og bindestrek, og begynn med en bokstav."
    :score-name-taken "Et annet stykke heter allerede «~A»."
    :score-renamed "Stykket heter nå «~A». Husk å bytte navnet i koden også: (music '~:*~A)."
    :score-out-of-range "Noen av notene ville havnet utenfor tonene clonsol kan spille, så ingenting ble flyttet."
    :score-selected "Valgt: takt ~D til ~D, ~D notelinje(r). Opp/ned, + og - flytter, Del sletter, Ctrl-C/X/V kopierer, klipper og limer inn."
    :score-room "Ledig: ~D lyder, ~D mønstre."
    :help-hint "? viser tastene."
    :score-help "Slik skriver du noter (? eller Esc lukker)
musa              en grå note viser hva du skriver: klikk for å skrive den,
                  og dra en note opp eller ned for å flytte den
Skriv, Visk, Velg blyant, viskelær (klikk på en note, eller dra over flere) og
                  velg (dra langs notelinjene)
pianoet           skriver noten du trykker på, der den blå ruta står
+ Instrument      legger til en notelinje med et nytt instrument (opptil fire)
navnet ▾          til venstre for en notelinje: klikk for å bytte instrument
                  eller nøkkel, eller for å fjerne notelinjen
Mer               viser resten: navn, tonart, taktart, styrke, takter,
                  kopier og lim inn

Tastene
c d e f g a h     skriver noten (b er b), med tonartens ♯ og ♭
1 2 4 8 6         hel, halv, fjerdedel, åttendel, sekstendel
.                 punktert         0   pause         t   bindebue
+ og -            halvtone opp og ned
opp og ned        ett trinn opp og ned (med Ctrl: en oktav)
                  (rett etter en note gjelder de den, ellers noten ved markøren)
venstre og høyre  forrige og neste note (med Ctrl: takt)
PgUp og PgDn      notelinjen over og under
Home og End       første og siste takt
Shift og pilene   velger et stykke (med Ctrl: hele takter, PgUp/PgDn: flere linjer)
Ctrl-C, X og V    kopierer, klipper ut og limer inn
Delete            sletter (Backspace: noten før)
Insert, Ctrl-Del  setter inn eller tar bort en takt
mellomrom         spiller fra takten markøren står i"
    :score-nothing-to-play "Skriv noen noter først, så har stykket noe å spille."
    :music-status "Mønster ~D, kanal ~D   ? viser tastene"
    :sdraw-loop-intro "Skriv inn et hvilket som helst Lisp-uttrykk, eller (AVBRYT) for å avslutte."
    :sdraw-result "Resultat: ~S"
    :scrawl-help "Kryp rundt i strukturen: A tar CAR, D tar CDR, B går tilbake, S går til starten, Q avslutter."
    :scrawl-atom "~A er ikke en cons-celle, så den har verken CAR eller CDR."
    :dtrace-enter "----Enter ~A" :dtrace-macro-enter "----Enter ~A-makro"
    :dtrace-returned "\\--~A returnerte" :dtrace-expanded "\\--~A utvidet til" :dtrace-form "Form"
    :dtrace-undefined "~S er verken en funksjon eller en makro, så den kan ikke spores."
    :dtrace-special "~S er en spesialoperator og kan ikke spores."
    :ppmx-expansion "Makroekspansjon:" :ppmx-first "Første trinn av ekspansjon:" :ppmx-final "Sluttekspansjon:"
    :step-help "Kommandoer: n (eller Enter) går til neste steg, s tar hele kallet i ett steg, u går ut av kallet, f fortsetter uten å stoppe, q avbryter."
    :ed-not-cart-file "~A er ikke en av spillets kodefiler."
    :ed-no-definition "Fant ikke definisjonen av ~A, verken i spillets kode eller i konsollen."
    :dribble-started "Tar nå opp i filen ~A" :dribble-finished "Ferdig med å ta opp i filen ~A"
    :dribble-file-header ";Tar opp i ~A" :dribble-file-started ";Opptaket startet ~A:"
    :no-frame-selected "Velg et kall i kallstakken i panelet først."
    :cannot-return-from-frame "Kan ikke returnere fra dette kallet (det er ikke kompilert for feilsøking)."
    :cannot-restart-frame "Kan ikke kjøre dette kallet på nytt (det er ikke kompilert for feilsøking)."
    :cannot-restart-system-frame "Bare kall av funksjoner du har skrevet selv, kan kjøres på nytt. Velg et av dem i kallstakken."
    :cannot-restart-frame-arguments "Kan ikke kjøre dette kallet på nytt: Lisp husker ikke lenger hvilke argumenter det fikk."
    :gc-done "Søppelsamlingen er ferdig. Omtrent ~:D byte ble frigjort."
    :hints-on "Kodetips er på: når du lagrer, ser clonsol etter kode som er vanskelig å lese. Ctrl-T slår dem av."
    :hints-off "Kodetips er av."
    :hints-unavailable "Fant ikke clint, så kodetipsene virker ikke."
    :hint-long-function "Tips: Denne funksjonen er ~@[~D linjer ~]lang. Kanskje en del av den kan bli en egen funksjon, med et navn som sier hva den gjør?"
    :hint-nesting "Tips: Her er det mange former inni hverandre~@[ (~D nivåer)~]. Prøv å gjøre den innerste delen til en egen funksjon, eller gi en del et navn med LET."
    :hint-dense-branch "Tips: Denne grenen gjør mye. Kanskje den kan bli en egen funksjon?"
    :hint-call-chain "Tips: Mange kall inni hverandre i ett uttrykk. Gi noen av mellomresultatene et navn med LET, så blir det lettere å lese."
    :hint-duplicate "Tips: ~@[~(~A~) ~]er definert flere ganger, og bare den siste definisjonen gjelder."
    :code-changed-outside "Koden ble endret utenfra (i Emacs, kanskje); her er den nye."
    :panel-title "Noe gikk galt"
    :panel-restarts "Velg hva som skal skje:"
    :panel-frames "Kallstakken (det siste kallet først):"
    :panel-more-restarts "Flere valg:"
    :panel-more-frames "… og ~D kall til i clonsol og Lisp selv (Enter viser dem)"
    :panel-hide-frames "Skjul kallene i clonsol og Lisp"
    :panel-help-panel "Tall eller Enter velger, piltastene flytter, Enter på en variabel viser innholdet, g viser koden til kallet, r kjører kallet på nytt. Tab: skriv under. F1: konsollen. Esc: stopp."
    :no-frame-source "Fant ikke koden til dette kallet i spillet ditt. Velg et av dine egne kall i kallstakken."
    :local-unavailable "Lisp har ikke lenger verdien til denne variabelen her i kallet."
    :local-unavailable-short "(ikke tilgjengelig)"
    :locals-more "… og ~D til"
    :panel-help-console "Konsollen regner inne i funksjonen din der det gikk galt (eller kallet du har valgt), så navnet på en variabel viser hva den inneholder. F2: koden. Esc eller Tab: tilbake til valgene."
    :panel-help-code "Du skriver i koden. Ctrl-Enter regner ut formen du har rettet. F1: konsollen, der du kan se på variablene i kallet. Esc: tilbake til valgene."
    :panel-help-editor "Du arbeider under panelet. F1: konsollen, F2: koden. Esc: tilbake til valgene."
    :panel-help-value "Skriv verdien i konsollen og trykk Enter. Esc: tilbake til valgene."
    :callback-error "Feil~@[ i ~A~]: ~A"
    :cart-stopped "Spillet ble stoppet."
    :bad-cart-name "~S kan ikke være navnet på et spill. Bruk små bokstaver, tall og bindestrek, og begynn med en bokstav."
    :no-such-cart "Fant ikke noe spill som heter ~A."
    :cart-exists "Det finnes allerede et spill som heter ~A."
    :missing-file "Spillet mangler filen ~A."
    :unreadable-file "Klarte ikke å lese ~A: ~A"
    :unsafe-data "~A inneholder noe annet enn data (lister, tall, tekster og symboler)."
    :default-game-name "mitt-spill"
    :no-cart "Ingen spill er åpent. Bruk (load-cart \"navn\") eller (new-cart \"navn\")."
    :bundle-bad-name "Denne .cart-filen vil lage filen «~A», og det godtar ikke clonsol: filnavnene i et spill kan ikke ha mapper i seg eller begynne med punktum."
    :bundle-no-files "~A er ikke en .cart-fil fra clonsol: den mangler linjene «;;; ---- filnavn ----» som skiller filene i spillet fra hverandre."
    :bundle-no-metadata "~A mangler filen cart.lisp, som alle spill har. Kanskje .cart-filen er ødelagt eller ikke laget av clonsol?"
    :import-missing "Fant ikke filen ~A. Et navn uten mappe, som «mitt-spill.cart», leter i hjemmemappen din."
    :import-directory "~A er en mappe, ikke en .cart-fil. Skriv navnet på .cart-filen inni mappen også."
    :import-not-text "~A er ikke tekst, så det kan ikke være en .cart-fil. Kanskje det er et bilde, en lyd eller et program?"
    :import-needs-name "Filen heter «~A», og det kan ikke være navnet på et spill (små bokstaver, tall og bindestrek). Gi spillet et navn selv, som andre argument: (import-cart ~S \"~A\")."
    :code-unreadable "Klarte ikke å lese ~A~@[ på linje ~D~]. ~A"
    :code-not-compiled "Lisp klarte ikke å kompilere filen; se meldingene over."
    :bad-sfx "Lydene eller musikken i spillet kan ikke brukes: ~A"
    :bad-score "Notene i spillet (score.lisp) kan ikke brukes: ~A"
    :no-such-pattern "Det finnes ingen musikk som starter på mønster ~S."
    :sfx-bank-full "Det er ikke plass til flere lydeffekter (64)."
    :pattern-bank-full "Det er ikke plass til flere mønstre (64)."
    :no-such-sfx "Lydeffekten ~S finnes ikke."
    :no-such-channel "~S er ikke en lydkanal. Kanalene er 0, 1, 2 og 3."
    :waveform-out-of-range "Bølgeform ~S finnes ikke. Bølgeformene er tallene 0 til 6, eller :triangle, :sawtooth, :square, :pulse, :narrow-pulse, :sine og :noise."
    :note-out-of-range "~(~A~) er utenfor tonene clonsol kan spille. De går fra c2 til ds7."
    :note-without-octave "~(~A~) er ikke en note: etter bokstaven (og s, # eller b) skal oktaven stå, et tall fra 2 til 7, som i c4, cs4 eller eb4."
    :bad-note-options "~(~S~) er ikke en note. Etter noten kan bare :wave, :volume og :effect stå, hver med en verdi, som i (c4 :wave :sine :volume 7)."
    :sound-setting-not-number "~(~S~) skal være et tall, men er ~S."
    :bad-sfx-loop "~S er ikke løkkepunkter. Skriv (start slutt), som (0 8)."
    :bad-sfx-notes "~S er ikke en liste med noter."
    :autosave-found "Det finnes en nyere autolagring av ~A i sikkerhetskopiene. (restore-autosave) henter den fram."
    :autosave-restored "Autolagringen av ~A er hentet fram. Den er ikke lagret ennå: Ctrl-S lagrer den."
    :no-autosave "Det finnes ingen autolagring av ~A."
    :no-backups "Det finnes ingen sikkerhetskopier av ~A."
    :no-such-backup "Det finnes ingen sikkerhetskopi som heter ~A av ~A. (list-backups \"~:*~A\") viser dem."
    :cart-restored "~A er hentet tilbake fra sikkerhetskopien ~A."
    :cart-deleted "Spillet ~A er flyttet til sikkerhetskopiene. (restore-cart \"~:*~A\") henter det tilbake."
    :autosave-failed "Autolagring feilet: ~A"
    :internal-error-intro "Noe gikk galt i clonsol selv, ikke i koden din."
    :internal-error "Noe gikk galt i clonsol selv, ikke i koden din. Konsollen fortsetter. (~A)"
    :window-title "clonsol"
    :window-title-cart "clonsol – ~A~:[~; •~]"
    :no-game-open "ingen spill"
    :games-title "Spillene dine"
    :games-new "Nytt spill"
    :games-examples "Eksempler:"
    :games-help "Velg et spill med pilene og Enter, eller klikk på det. Esc eller Ctrl-O lukker."
    :games-naming "+ Nytt spill: ~A_"
    :games-naming-help "Skriv navnet på det nye spillet og trykk Enter. Små bokstaver, tall og bindestrek, og begynn med en bokstav. Esc avbryter."
    :games-bad-name "Det kan ikke være navnet på et spill. Bruk små bokstaver, tall og bindestrek, og begynn med en bokstav."
    :games-opened "Åpnet ~A."
    :games-made "Laget og åpnet ~A."
    :games-failed "Kunne ikke åpne spillet: ~A"
    :language-saved "clonsol er på norsk fra neste gang du starter den."
    :language-unknown "~S er ikke et språk clonsol har. Skriv (use-language :no) for norsk eller (use-language :en) for engelsk."
    :startup-failed "clonsol kunne ikke starte: ~A"
    :selftest-title "clonsol selvtest")
  "Message keys and their Norwegian texts; messages-en.lisp has the English ones.")

(defvar *messages* *norwegian-messages*
  "Message keys and their texts in the language in use (SET-LANGUAGE).")

(defparameter *norwegian-descriptions*
  '(;; Graphics
    :cls "Visker ut hele skjermen med fargen (0, svart, hvis du lar den være)."
    :pset "Tegner ett punkt i x, y."
    :pget "Fargen punktet x, y har nå. Utenfor skjermen er svaret 0."
    :line "Tegner en strek fra x0, y0 til x1, y1."
    :rect "Tegner kanten av et rektangel med hjørner i x0, y0 og x1, y1."
    :rectfill "Tegner et fylt rektangel med hjørner i x0, y0 og x1, y1."
    :circ "Tegner kanten av en sirkel med midten i x, y og radius r."
    :circfill "Tegner en fylt sirkel med midten i x, y og radius r."
    :color "Bytter tegnefargen, den som brukes når du ikke gir en farge."
    :camera "Flytter alt du tegner etterpå x punkter til venstre og y punkter opp. (camera) setter kameraet tilbake."
    :clip "Tegn bare inne i rektangelet som begynner i x, y. (clip) lar deg tegne overalt igjen."
    :pal "Tegn fargen «fra» som fargen «til». (pal) setter alle fargene tilbake."
    :palt "Bestemmer hvilken farge som er gjennomsiktig i figurene. (palt) setter alt tilbake, så bare farge 0 er gjennomsiktig."
    ;; Text
    :text "Skriver en tekst, et tall eller et symbol med øverste venstre hjørne i x, y. Med bredde blir lange linjer delt mellom ordene."
    :text-width "Hvor mange punkter bred teksten blir når TEXT skriver den."
    ;; Sprites and map
    :spr "Tegner figur n med øverste venstre hjørne i x, y. :w og :h tegner flere figurer som én, :flip-x og :flip-y speilvender."
    :sspr "Tegner en bit av figurarket på skjermen, og kan strekke den til en annen størrelse med :dw og :dh."
    :sget "Fargen til punktet x, y i figurarket."
    :sset "Endrer fargen til punktet x, y i figurarket."
    :fget "Sant hvis figur n har flagget (0 til 7). Uten flagg: alle åtte flaggene som ett tall."
    :fset "Slår et flagg for figur n på eller av: (fset 16 0 t) slår på flagg 0."
    :mget "Figuren i rute x, y i kartet. Ruter teller i ruter, ikke punkter."
    :mset "Legger figur n i rute x, y i kartet. Figur 0 tømmer ruten."
    :tilemap "Tegner en bit av kartet: w ganger h ruter fra rute cx, cy, med øverste venstre hjørne i x, y på skjermen."
    ;; Input
    :btn "Sant så lenge knappen (:left :right :up :down :a eller :b) holdes nede. Bruk den til å gå og løpe."
    :btnp "Sant i det bildet knappen trykkes ned, og så igjen litt etter litt mens den holdes. Bruk den til å hoppe og skyte."
    :mouse-x "Hvor musa er på skjermen, bortover, i punkter."
    :mouse-y "Hvor musa er på skjermen, nedover, i punkter."
    :mouse-button "Sant mens musknappen holdes nede: 1 er venstre, 2 er midten og 3 er høyre."
    :mouse-buttonp "Sant i det bildet musknappen trykkes ned, også når du bare tapper raskt på styreflaten. Bruk den til å klikke."
    ;; Sound
    :sfx "Spiller en lyd: et nummer fra 0 til 63, eller navnet fra defsfx. :loop t spiller den om og om igjen."
    :sfx-stop "Stopper lyden på kanalen, eller alle lydene."
    :music "Spiller en sang: navnet fra defsong, eller mønsteret den begynner med. :fade lar den komme gradvis."
    :music-stop "Stopper musikken, eller lar den dø ut over :fade millisekunder."
    :sound "Som defsfx, men tonene er en liste som regnes ut. Husk ' foran navnet."
    :defsfx "Lager en lyd med et navn av tonene som står skrevet, som (defsfx hopp (:speed 2) c4 g4)."
    :song "Som defsong, men mønstrene er en liste som regnes ut. Husk ' foran navnet."
    :defsong "Lager en sang med et navn av mønstre, der hvert mønster er én lyd for hver kanal."
    :transpose "Den samme melodien flyttet opp så mange halvtoner, eller ned med et negativt tall. 12 er en oktav."
    :repeat-notes "Melodien spilt så mange ganger etter hverandre."
    :sfx-code "defsfx-formen som lager en lyd fra lydeditoren, så du kan kopiere den inn i koden."
    ;; Time
    :frame-count "Hvor mange bilder som er tegnet siden spillet startet. Det er 30 bilder i sekundet."
    :seconds "Hvor mange sekunder spillet har gått, som et desimaltall."
    ;; Errors
    :retry "Valget «Prøv igjen» i panelet når noe går galt: kjør det som feilet en gang til."
    :skip-frame "Valget «Hopp over bildet» i panelet når noe går galt: gå videre til neste bilde."
    :*errors-to-sly* "Når den er sann og Emacs er koblet til, går feil til Emacs i stedet for til panelet."
    ;; Console commands
    :new-cart "Lager et nytt spill med navnet, lagrer det og åpner det."
    :load-cart "Åpner spillet med navnet. Et eksempelspill blir kopiert til dine egne spill første gang."
    :save-cart "Lagrer spillet som er åpent (det samme som Ctrl-S)."
    :run-cart "Kjører spillet fra begynnelsen (det samme som Ctrl-R)."
    :stop-cart "Stopper spillet (det samme som Esc). Variablene beholder verdiene sine."
    :reload-cart "Leser koden på nytt, men variablene beholder verdiene sine."
    :reset-cart "Glemmer alt spillet husker, leser koden på nytt og starter spillet helt på nytt."
    :list-carts "Viser navnene på alle spillene dine og eksempelspillene."
    :export-cart "Pakker spillet i én .cart-fil i hjemmemappen din."
    :import-cart "Pakker ut et spill fra en .cart-fil. Åpne det etterpå med load-cart."
    :export-web "Lager en nettside som spiller spillet i en hvilken som helst nettleser: en mappe til en nettside, eller med :single-file t én .html-fil som også kan åpnes rett fra disken."
    :restore-autosave "Henter fram autolagringen av spillet som er åpent. Ctrl-S lagrer den."
    :list-backups "Viser sikkerhetskopiene av spillet med navnet, den nyeste først."
    :restore-cart "Henter tilbake et spill fra den nyeste sikkerhetskopien, eller fra den du nevner. Også et spill du har slettet."
    :delete-cart "Sletter spillet med navnet ved å flytte det til sikkerhetskopiene, så restore-cart kan hente det tilbake."
    :rename-cart "Gir et spill et nytt navn. Det gamle ligger igjen blant sikkerhetskopiene."
    :watch "Viser verdien av en form under spillet mens det går, for eksempel (watch '*poeng*)."
    :web-start "Viser editorene i nettleseren på en telefon eller et nettbrett på samme nett, så du kan tegne og skrive musikk med penn. Lenken står i konsollen."
    :web-stop "Slutter å vise editorene i nettleseren."
    :unwatch "Slutter å vise verdien av formen, eller av alle formene uten noe argument."
    :use-language "Velger språket clonsol snakker fra neste gang du starter den: (use-language :no) for norsk, (use-language :en) for engelsk."
    :help "En kort oversikt over taster, editorer og kommandoer. Med et navn, som (help 'spr), forteller den hva det gjør."
    :main "Starter clonsol. Den bruker du ikke selv: clonsol kjører den når programmet starter."
    :version "Hvilken versjon av clonsol dette er."
    ;; The book's tools
    :sdraw "Tegner en liste som bokser og piler, slik boka viser cons-celler."
    :sdraw-loop "En REPL som også tegner hvert svar med sdraw. (avbryt) avslutter."
    :scrawl "Kryp rundt i en liste: ta CAR eller CDR om og om igjen, gå tilbake eller begynn forfra."
    :dtrace "Viser hvert kall til funksjonene du nevner: argumentene inn og verdiene ut."
    :duntrace "Slutter å vise kallene til funksjonene du nevner, eller til alle."
    :ppmx "Viser hva en makro blir til: første trinn og hele ekspansjonen."
    :return-from-frame "Returnerer verdien fra kallet du har valgt i panelet, og programmet fortsetter som om kallet svarte det."
    :restart-frame "Kjører kallet du har valgt i panelet på nytt, med de samme argumentene og funksjonen slik den er nå. Programmet fortsetter derfra."
    :*inspected* "Verdien inspektøren viser, eller viste sist. (setf (punkt-x *inspected*) 3) endrer den."
    :gc "Rydder minnet nå (søppelsamling) og forteller omtrent hvor mye som ble frigjort.")
  "A Norwegian description of each exported symbol of CLONSOL and
CLONSOL-TOOLKIT, keyed by the symbol's name as a keyword, for Ctrl-H and the
argument hints. The docstrings stay English for developers.")

(defvar *descriptions* *norwegian-descriptions*
  "The descriptions in the language in use (SET-LANGUAGE).")

(defun symbol-description (symbol)
  "The description of SYMBOL for the user if it is one of clonsol's exported symbols, else nil."
  (and (symbolp symbol)
       (member (symbol-package symbol)
               (list (find-package '#:clonsol) (find-package '#:clonsol-toolkit)))
       (eq (nth-value 1 (find-symbol (symbol-name symbol) (symbol-package symbol))) :external)
       (getf *descriptions* (intern (symbol-name symbol) '#:keyword))))

;;; MSG is called for every label the UI lays out and draws, so it looks
;;; the text up in a hash table made from *MESSAGES* rather than walking the
;;; list, and a text with no directive and no arguments is copied, not
;;; formatted. The table is made again when *MESSAGES* is another list:
;;; change a text by defining the variable again, not the list in place.

(defvar *message-index* nil
  "(messages . table): *MESSAGES* as it was when TABLE, a hash table from key
to (text . plain), was made from it; PLAIN is true of a text with no FORMAT
directive.")

(defun index-messages (messages)
  "A hash table from each key of MESSAGES to its text and whether it is plain."
  (let ((table (make-hash-table :test 'eq :size (floor (length messages) 2))))
    (loop for (key text) on messages by #'cddr
          ;; As GETF does, the first of two texts for a key is the one.
          unless (gethash key table)
            do (setf (gethash key table) (cons text (not (find #\~ text)))))
    table))

(defun message-index ()
  "The table for *MESSAGES* as it is now: made again when the variable has
another list (bound in a test, or defined again in a running image)."
  (let ((index *message-index*))
    (unless (and index (eq (car index) *messages*))
      (setf index (cons *messages* (index-messages *messages*))
            *message-index* index))
    (cdr index)))

(defun msg (key &rest arguments)
  "The text for KEY in the language in use, formatted with ARGUMENTS."
  (let ((entry (gethash key (message-index))))
    (cond ((null entry) (format nil "[~(~A~)]" key))
          ((and (cdr entry) (null arguments)) (copy-seq (car entry)))
          (t (apply #'format nil (car entry) arguments)))))
