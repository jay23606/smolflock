# Publishing SmolFlock on Google Play

Everything Google asks for, in the order of Play Console. The file to upload is made by
`app/packaging/android/build_store.sh`.

| | |
|---|---|
| App name | SmolFlock: Private Offline AI |
| Package | `com.silifton.smolflock` |
| Category | Productivity |
| Free or paid | Free, no ads, no purchases |
| Contact | hello@silifton.com |
| Website | https://smolflock.zamansheikh.com |
| Privacy policy | https://smolflock.zamansheikh.com/privacy/ |

Texts are in [`listing`](listing), in English and Bengali. Pictures are in
[`graphics`](graphics).

## 1. The signing key: decide this before the first upload

Google signs the app that people get. **Use our own key for that**, the one that also signs
the APK on GitHub. Then people can change between the two and keep their chats. This can
only be chosen before the first release:

1. Create the app, then open **Test and release → App integrity → Play app signing**.
2. Choose **Use a different key → Export and upload a key from Java KeyStore**.
3. Follow Google's steps with the keystore of SmolFlock. The keystore and its passwords
   are where all our signing keys are. They never belong into this repository.

If you skip this, Google makes its own key. The app works just as well, but nobody can
change between the two versions without removing the app first.

## 2. App content

**Privacy policy:** the address above.

**App access:** all functionality is available without special access. Add this note for
the reviewers:

> No account is needed. Tap Start, then "Choose a model" and pick "Qwen3.5 0.8B" (533 MB,
> the smallest). When the download is finished, you can chat. The models run on the phone,
> so the first answer takes a few seconds. To report an answer, tap the flag below it.
> "Lend this phone" on the Devices page starts the foreground service.

**Ads:** no.

**Content rating:** category "All other app types". Violence, sexuality, language, drugs,
gambling: no. Users can interact or exchange content with other people: no, only with their
own devices. Shares location: no. If it asks about AI: yes, the app writes texts with AI,
harmful requests are refused, and answers can be reported inside the app.

**Target audience:** 18 and over. The app is not made for children.

**News app, COVID-19, government, financial features, health:** no.

**Data safety**

| Question | Answer |
|---|---|
| Does the app collect or share user data? | Yes, only reports that people send |
| Is all data encrypted in transit? | Yes |
| Can users ask for deletion? | Yes, by email. Reports are also deleted after 90 days |
| Which data | Messages → Other in-app messages |
| Collected or shared | Collected, not shared |
| Processed only for a moment | No |
| Required or optional | Optional: people choose to send it |
| Why | App functionality; Fraud prevention, security and compliance |

Why nothing else: chats stay on the phone. Between a person's own devices they are
encrypted end to end, and the relay keeps nothing and cannot read them.

**Advertising ID:** not used.

**Foreground service:** type **Connected device**.

> *What it does:* The user taps "Lend this phone". From then on, their own other devices,
> which share a secret code, can send this phone text to process with the AI model on it,
> over the local network or an encrypted connection. A notification shows that it is
> running and has a Stop button. It ends when the user stops it or closes the app.
>
> *If it were delayed or interrupted:* The person's computer is waiting for the answer at
> that moment. Without the service, Android closes the connection as soon as the screen
> turns off, and the answer is lost.

Google wants a link to a video. Upload [`graphics/lending.mp4`](graphics/lending.mp4) to
YouTube as "Unlisted" and paste its address.

**AI-generated content:** SmolFlock is a chatbot, so Google's policy for it applies. People
can report an answer without leaving the app (the flag below each answer), and the models
are told to refuse hateful, sexual and violent texts. Read the reports from time to time:

```bash
ssh <server> 'cat /var/lib/private/smolflock-reports/*.json'
```

## 3. Release

Start with **Internal testing** and install it from there once. It is the same file that
people will get, signed by Google. Then use **Production**, or **Closed testing** if Google
asks for it first.

What is new (at most 500 characters):

> Your own AI, on your own phone. Free, private and without internet. New: give your
> devices different talents. One does the math, another one translates, and they answer
> your question together.

## 4. Each update

1. Raise both numbers in `app/pubspec.yaml`, such as `0.4.2+6`.
2. Run `app/packaging/android/build_store.sh` and upload the file.
3. If the app sends or stores something new, change the privacy policy and these answers
   first.
