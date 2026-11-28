# People

An iPhone address book where every contact has a **context**: how you know them.
Deleting a contact takes one swipe, and new contacts are saved to Apple Contacts so caller ID keeps working.

Layout proposals: https://claude.ai/artifact/Fx4fWuRUGE2zfKxVaFmWHJ

## What's in it

| Screen | From proposal | What it does |
|---|---|---|
| People list | A1 | A–Z list with the context under each name, filter chips, search across name/context/company/notes. Swipe left to delete, with 5 seconds to Undo |
| Select & delete | B2 | ⋯ menu › Select & delete. Tick many, delete in one go |
| Contact detail | A2 | Every field, Call / Message / Email buttons, delete button in the toolbar |
| New / edit contact | B3 | Context first and required (group chip, free-text detail, or both) |
| Import from iPhone | A3 menu | Copies Apple Contacts in. Nothing on the phone changes |
| Needs context | C3 | Card-by-card sorting of imported people: give a context and Keep, or Delete. Swipe works too |
| Recently deleted | | Restore within 30 days |
| Manage contexts, Settings | | Rename/recolour groups. Turn the Apple sync on or off |

Fields: first name, last name, context, phone, email, address (street, town, postcode, country), company, notes.

## How it works with Apple Contacts

- **Saving a contact** (new or edited) adds it to Apple Contacts **if it isn't already there**. To check, it looks for the same phone number, then the same email, then the exact same name. If it finds a match, it links to that card and only fills in the fields that card is missing. Otherwise it creates a new card.
- **Nothing in Apple Contacts gets removed by an edit.** If you change a phone number or email here, the old value in Apple is replaced with the new one. Other numbers, photos, birthdays and so on stay as they are.
- **Context and notes stay in this app.** Apple only lets apps read or write the Notes field if it grants them a special entitlement.
- **Deleting** here also deletes the card from Apple Contacts, about 5 seconds later (after the Undo window). You can turn this off in Settings. If it's off, deleted people are remembered, and the next import won't bring them back.
- **Import** only reads. It brings in the first phone number, email and address of each person.

## Run it on your iPhone (free, no paid developer account)

You need a Mac with **Xcode 16 or later** and an iPhone on **iOS 17 or later**.

1. Open `People.xcodeproj` in Xcode.
2. **Xcode › Settings › Accounts**: add your normal Apple ID. You get a free "Personal Team".
3. Select the **People** target › **Signing & Capabilities** › Team: choose *Your Name (Personal Team)*.
   If Xcode says the bundle identifier isn't available, change `com.marktatham.people` to something unique, such as `com.marktatham.people2`.
4. Plug in your iPhone and choose it as the run destination at the top of the Xcode window.
   The first time, the iPhone asks you to turn on **Settings › Privacy & Security › Developer Mode** and restart.
5. Press **Run** (⌘R).
   The first launch is blocked until you trust your own certificate: **Settings › General › VPN & Device Management** › your Apple ID › Trust.
6. In the app, tap **⋯ › Import from iPhone** and allow access to Contacts. Choose **full access**: with limited access the app can only see the people you pick.

### The 7-day limit with a free account

With a free account, the app stops opening 7 days after you install it. **Your data isn't lost.** Plug the phone in (or use Wi-Fi: Xcode › Window › Devices and Simulators › *Connect via network*) and press Run again, and it reinstalls with everything still there.
Contacts it has already saved to Apple Contacts keep showing on caller ID even while the app is expired.

The free account also allows at most 3 of your own apps on the phone at once.

## Project layout

```
People/
  PeopleApp.swift              app entry, toast overlay, startup tasks
  Models/                      Contact, ContextGroup (SwiftData)
  Services/AppleContactsService.swift   reading from and writing to Apple Contacts
  Services/ContactSync.swift   sync, delete/undo/restore, import, preferences
  Views/                       screens
```
