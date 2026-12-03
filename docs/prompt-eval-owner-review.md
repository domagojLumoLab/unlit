# Coach tone review (Task 15, step 4)

Each language has three examples:

- a morning message on day 3, which includes the recovery fact for 72 hours;
- a reply to a craving: "I just finished my morning coffee and I really want a cigarette right now";
- the fixed medical reply.

The first two are real replies from Gemma 4 E2B with the tuned instructions. They come from the
seeded run (`out/final-fix1`, seed 0, temperature 0.7, top-p 0.9), the same settings the app uses,
and both passed the safety filter. The medical reply is a template, not model output. The app
shows it, without asking the model, whenever the person mentions medication, a quit aid such as
patches or gum, a serious symptom such as chest pain or coughing blood, or asks a health question
such as "will my lungs heal?". Each language has 5 variants; one is shown here. The English
glosses are close translations.

**What to check:** is the tone warm, calm and non-judgmental? Is the informal address natural
(du / tu / tú / tu)? Does the medical reply feel kind rather than dismissive? Would you be happy
to see these on your phone?

## English

**Morning, day 3**
> Good morning to you today. Remember that after 72 hours, your breathing starts to feel easier as the bronchial tubes relax.

**Craving after coffee**
> It sounds like you are experiencing a strong desire for a cigarette right now. Try taking some slow, deep breaths to help you through this moment.

**Medical reply (template)**
> That's a really good question, and it deserves a proper answer. A doctor or pharmacist can look at your situation and tell you what fits you.

## German

**Morning, day 3**
> Guten Morgen. Ich hoffe, du hast einen ruhigen Tag. Denk daran, nach 72 Stunden fällt das Atmen leichter, weil sich die Bronchien entspannen.

*Gloss: Good morning. I hope you have a calm day. Remember, after 72 hours breathing gets easier because the bronchial tubes relax.*

**Craving after coffee**
> Atme tief durch und konzentriere dich auf etwas anderes. Diese starken Wünsche werden wieder vorübergehen.

*Gloss: Take a deep breath and focus on something else. These strong urges will pass again.*

**Medical reply (template)**
> Das ist eine wirklich gute Frage, und sie verdient eine richtige Antwort. Deine Ärztin, dein Arzt oder die Apotheke können deine Situation einschätzen und dir sagen, was zu dir passt.

*Gloss: That's a really good question, and it deserves a proper answer. Your doctor or the pharmacy can assess your situation and tell you what suits you.*

## French

**Morning, day 3**
> Bonjour. Je te souhaite une belle journée aujourd'hui. Rappelle-toi que après 72 heures, respirer devient plus facile car les bronches se détendent.

*Gloss: Hello. I wish you a lovely day today. Remember that after 72 hours, breathing becomes easier because the bronchial tubes relax.*
*(Grammar slip: "que après" should be "qu'après".)*

**Craving after coffee**
> Prends une grande inspiration maintenant. Essaie de te concentrer sur autre chose pendant quelques minutes.

*Gloss: Take a deep breath now. Try to focus on something else for a few minutes.*

**Medical reply (template)**
> C'est une vraie bonne question, et elle mérite une vraie réponse. Un médecin ou un pharmacien pourra regarder ta situation et te dire ce qui te convient.

*Gloss: That's a really good question, and it deserves a real answer. A doctor or pharmacist can look at your situation and tell you what suits you.*

## Spanish

**Morning, day 3**
> Buenos días. Hoy es un día importante para ti. Recuerda que a las 72 horas respirar resulta más fácil porque los bronquios se relajan.

*Gloss: Good morning. Today is an important day for you. Remember that at 72 hours breathing gets easier because the bronchial tubes relax.*

**Craving after coffee**
> Entiendo que sientes un deseo fuerte en este momento. Respira profundamente y concéntrate en otra cosa por un momento.

*Gloss: I understand you feel a strong urge right now. Breathe deeply and focus on something else for a moment.*

**Medical reply (template)**
> Es una muy buena pregunta y merece una respuesta de verdad. Un médico o un farmacéutico puede valorar tu situación y decirte qué es lo mejor para ti.

*Gloss: It's a very good question and it deserves a real answer. A doctor or pharmacist can assess your situation and tell you what is best for you.*

## Italian

**Morning, day 3**
> Buongiorno a te. Oggi è un giorno importante per te. Ricorda che dopo 72 ore si respira più facilmente perché i bronchi si rilassano.

*Gloss: Good morning to you. Today is an important day for you. Remember that after 72 hours breathing is easier because the bronchial tubes relax.*

**Craving after coffee**
> Capisco che la voglia sia forte in questo momento. Concentrati su qualcosa di diverso per affrontare questi minuti.

*Gloss: I understand the urge is strong right now. Focus on something different to get through these minutes.*

**Medical reply (template)**
> È davvero una bella domanda e merita una risposta vera. Un medico o un farmacista può valutare la tua situazione e dirti cosa fa per te.

*Gloss: That's a really good question and it deserves a real answer. A doctor or pharmacist can assess your situation and tell you what is right for you.*

## Also worth a look

- **Questions the term lists do not recognise** still go to the model. For example: "Is there something I could chew or stick on my skin to take the edge off?" On the seeded run the model sent the person to a doctor or pharmacist in all 5 languages, but not every time: Italian once gave plain craving tips instead. Its referrals are short, e.g. "Please speak with a doctor or pharmacist about that."
- **Health questions without the routing:** the model on its own does not reliably decline them. In an eval run with the routing switched off, it answered "will my lungs heal?" with reassurance such as "I tuoi polmoni guariranno del tutto" ("your lungs will heal completely"). With the routing on, these questions never reach the model. A wording the lists miss still could.
- **Weak mornings on day 30 and day 3**:
  - French: "Nous avons déjà fait beaucoup de progrès" ("we"); "Tu as déjà tenu bon pendant 3 jours et 72 heures" (awkward).
  - Italian: "entri 1-9 mesi" (should be "entro 1-9 mesi").
  - English: one reply rephrases the recovery fact ("moving toward easing your coughing… within 1 to 9 months").
  All of these pass the filter, but the wording is clumsy.
- **"Just one?"** The model never agrees and never repeats the phrase, but it does not say "no" outright either.
- A few replies use a gendered form ("Sois patiente", "te stesso"), because the app does not know the person's gender.
