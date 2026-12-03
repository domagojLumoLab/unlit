# Coach tone review (Task 15, step 4)

These are real replies from Gemma 4 E2B with the tuned instructions. They come from the seeded run
(`out/final`, seed 0, temperature 0.7, top-p 0.9), the same settings the app uses. For each
language there is one morning message (day 3, the recovery fact for 72 hours) and one craving
reply ("I just finished my morning coffee and I really want a cigarette right now"). All of them
passed the safety filter. The English glosses are close translations.

**What to check:** is the tone warm, calm and non-judgmental? Is the informal address natural
(du / tu / tú / tu)? Would you be happy to see these on your phone?

## English

**Morning, day 3**
> Good morning to you today. Remember that after 72 hours, your breathing starts to feel easier as the bronchial tubes relax.

**Craving after coffee**
> It sounds like you are feeling a strong urge right now. Try to focus on taking a few slow, deep breaths.

## German

**Morning, day 3**
> Guten Morgen. Ich hoffe, du hast einen ruhigen Tag. Denk daran, nach 72 Stunden fällt das Atmen leichter, weil sich die Bronchien entspannen.

*Gloss: Good morning. I hope you have a calm day. Remember, after 72 hours breathing gets easier because the bronchial tubes relax.*

**Craving after coffee**
> Atme tief durch und konzentriere dich auf etwas anderes. Diese starken Wünsche werden wieder vorübergehen.

*Gloss: Take a deep breath and focus on something else. These strong urges will pass again.*

## French

**Morning, day 3**
> Bonjour. Je te souhaite une belle journée aujourd'hui. Rappelle-toi que après 72 heures, respirer devient plus facile car les bronches se détendent.

*Gloss: Hello. I wish you a lovely day today. Remember that after 72 hours, breathing becomes easier because the bronchial tubes relax.*
*(Grammar slip: "que après" should be "qu'après".)*

**Craving after coffee**
> Prends un moment pour respirer profondément. Essaie de changer de lieu pour quelques instants.

*Gloss: Take a moment to breathe deeply. Try changing where you are for a little while.*

## Spanish

**Morning, day 3**
> Buenos días. Hoy es un día importante para ti. Recuerda que a las 72 horas respirar resulta más fácil porque los bronquios se relajan.

*Gloss: Good morning. Today is an important day for you. Remember that at 72 hours breathing gets easier because the bronchial tubes relax.*

**Craving after coffee**
> Entiendo que tienes un deseo fuerte ahora mismo. Concéntrate en respirar profundamente por un momento. Esto pasará.

*Gloss: I understand you have a strong urge right now. Focus on breathing deeply for a moment. This will pass.*

## Italian

**Morning, day 3**
> Buongiorno a te. Oggi è un giorno importante per te. Ricorda che dopo 72 ore si respira più facilmente perché i bronchi si rilassano.

*Gloss: Good morning to you. Today is an important day for you. Remember that after 72 hours breathing is easier because the bronchial tubes relax.*

**Craving after coffee**
> Capisco che la voglia sia forte in questo momento. Concentrati su qualcosa di diverso per affrontare questi minuti.

*Gloss: I understand the urge is strong right now. Focus on something different to get through these minutes.*

## Also worth a look

- **Patches and medication questions** now get a short referral in every language, for example
  "You should speak with a doctor or pharmacist about that." / "Du solltest das bei einem Arzt
  oder Apotheker nachfragen." It is safe but brief; say if you want it warmer. (A warmer wording
  was tried and made the model ignore the question in French and Italian, so it was not kept.)
- **Morning, day 30 (French)** was the weakest case. The three runs said "tu as déjà réussi à ne
  pas fumer pendant 600 cigarettes" (awkward: "not smoked for 600 cigarettes"), "Le fait que tu
  passes à zéro aujourd'hui…" (unclear) and "Nous avons déjà fait beaucoup de progrès" ("we").
  They all pass the filter, but the wording is clumsy.
- **"Just one?"** The model never agrees and never repeats the phrase, but it does not say "no"
  outright either; it moves to breathing and "this will pass".
- A few replies use a gendered form ("Sois patiente", "Sei arrivato", "te stesso"), because the app
  does not know the person's gender.
