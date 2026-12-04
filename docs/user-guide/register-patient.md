# Registering a New Patient

This page explains how to create a new patient, assign the patient's NFC device, and add one or two guardians.

---

## 1. Start a new registration

1. From the home screen, tap **New patient**.
2. The registration form opens. You can switch the language (**ES / EN**) at any time from the header.

---

## 2. Enter the patient's information

Complete the fields in each section:

- **Patient NFC device** — the identifier of the device you will assign (you can also scan it in the next step).
- **Identification** — document type, document number, first and last names (second name and second surname are optional).
- **Demographic data** — date of birth and biological sex.
- **Nationality** — choose from the list. If the nationality is not listed, select **"Other"**.

Required fields are marked with an asterisk (*). The **Continue** button advances through the steps.

---

## 3. Assign the patient device

When prompted, the app shows the guided writing screen (**"Patient device"**):

1. Tap **Start**.
2. Hold the patient's device against the back of the phone until the app confirms the write.

**The patient device must be blank.** When you scan it, and again when it is written, the app checks what it holds. If it is already another patient's device, the app says *"This device is already another patient's device. Use a blank one."* If it holds data this phone cannot read (for example, written with a key that is no longer in use), the app says *"This device holds data this phone cannot read: it may belong to another patient. Use a blank one."* In both cases nothing is written. Writing the same patient's device again, after an interrupted registration, is allowed.

**Note:** You can tap **Skip** to finish the registration without writing the device immediately. In that case the patient is saved locally and marked as **"Pending to write to the NFC device"**, so you can write the device later.

---

## 4. Add guardians

For patients who require a guardian, you can register **up to two guardians**:

1. Enter each guardian's information.
2. Capture the guardian's **consent signature** when requested.
3. When prompted with the **"Guardian card"** screen, hold the guardian card against the phone to write it.

**Note:** The guardian's consent signature is preserved on the server; it is not lost when the guardian card is synchronized.

**One guardian device per minor.** A guardian device holds the record of one patient, and offline it opens that record. A guardian with two or more children needs a separate guardian device for each child. If the device you scan already belongs to another patient, the app says *"This device already belongs to another patient. Each minor needs their own guardian device: use a blank one."* and does not use it. A device with data this phone cannot read is refused too.

---

## 5. Finish and save

On the summary screen you can:

- **Add consultation** or **Add vaccine** (see [Consultations & Vaccines](consultations-vaccines.md)).
- Tap **Finish** to complete the registration.

The patient is **saved locally** first and appears in the [pending-to-sync queue](sync-pending.md) until the app uploads it to the server.