// lib/src/features/legal/privacy_policy_text.dart
//
// The Privacy Policy v1.0 as published with the backend documentation
// (docs/legal/privacy-policy.md and privacy-policy-es.md, backend develop at
// 2e5f000), without the line that links to the other language on the site.
// Kept in code, not as an asset, so the dialog shows it at once and offline.
// Do not edit by hand: a new version of the policy replaces both texts and
// kPrivacyPolicyVersion.

/// The Privacy Policy v1.0 in English, as Markdown.
const String kPrivacyPolicyEn = r'''
# Privacy Policy — Personal Data Processing Policy

**Health Without Borders** · Version 1.0 (standalone edition) — effective 17 December 2026

**Purpose of this document:** To describe the conditions under which Guane Enterprises SAS processes personal data — including sensitive health data of children and adolescents — through the Health Without Borders platform, in compliance with Law 1581 of 2012 and related regulations.

## 1. Data Controller, Data Protection Officer, and Processor

**1.1.** Data Controller: Guane Enterprises SAS, CL 67 52 20, Complejo Ruta N, OF 1040, Medellín, Antioquia, Colombia. Inquiries: contact@guane.com.co — Subject: "Personal Data — Health Without Borders". Phone: +57 315 567 5665.

**1.2.** Data Protection Officer (DPO): Guane Enterprises SAS has designated a Data Protection Officer responsible for all requests related to personal-data processing on the platform, in line with External Circular 002 of 2015 of the SIC on the data of children and adolescents. Contact: contact@guane.com.co — Subject: "Children's Personal Data — Health Without Borders". Response times: 10 business days for inquiries, 15 business days for complaints (extendable with prior notice to the applicant, Arts. 14–15, Law 1581 of 2012).

**1.3.** Technical Data Processor: Google LLC (Google Cloud Platform), region us-central1 (Iowa, USA). This international transfer is conducted under Article 26 of Law 1581 of 2012, supported by the Data Processing Addendum (DPA) executed between Guane Enterprises SAS and Google LLC. Data is stored with AES-256 encryption at rest. In the same region, Google LLC also processes, with its Gemini artificial-intelligence model (Vertex AI), the clinical notes of each consultation and the descriptions of chronic conditions and family history, to suggest ICD diagnosis codes; the notes are sent as written, and the platform keeps only the codes the model returns. Data subjects may request a copy of the protection instrument at contact@guane.com.co.

## 2. Data we process

Health data is sensitive data under Article 5 of Law 1581 of 2012; its processing requires explicit authorization, and authorization is never a condition for a child to receive emergency medical care. Without the authorization, a child may only be registered in the medical emergencies described in §8. The processing of children's and adolescents' data respects their prevailing rights and best interest (Art. 44, Political Constitution; Art. 7, Law 1581 of 2012; Law 1098 of 2006): it is carried out with the authorization of the legal representative, and minors aged 12 or older are heard and give their assent in accordance with their progressive autonomy, as recorded in the consent instrument.

**2.1.** Child data: full name and date of birth; country of origin (used to adapt international vaccination protocols); identity document number if available (not mandatory); the NFC device serial number — a technical code that any NFC reader can read and that is not secret: it only lets authenticated users of the platform find the record, and it constitutes personal data under Law 1581 of 2012 (it is not biometric data and contains no direct medical information); medical history (ICD-10/ICD-11 diagnoses, disease history, personal and family history); vaccination record (date, dose, place); identified allergies with reaction type and severity; physical data (weight, height, blood type); and, as optional sensitive data required by the Digital Health Care Summary (Resolution 1888 of 2025), ethnic group and community, disability and gender identity.

**2.2.** Legal representative / guardian data: full name; relationship to the child; phone contact number; type and number of identity document (optional); email (optional); the handwritten signature of the authorization; and the serial number of the guardian's NFC device. For a second guardian, if any: name and phone.

**2.3.** Not collected: biometric data, real-time geolocation or financial information.

**2.4.** Anonymized statistics: the platform may generate fully anonymized public-health statistics with no possibility of re-identification; such data falls outside Law 1581 of 2012.

## 3. Purposes of processing

Data is used exclusively for: (a) ensuring continuity of medical care for the child throughout the migration corridor, allowing any authorized care point to consult prior medical history; (b) preventing duplicate vaccine administration and the administration of medications to which the child has a known allergy; (c) facilitating interoperability of clinical data among participating health organizations, in alignment with the HL7 FHIR R4 standard established by Resolution 1888 of 2025 (Digital Health Care Summary — RDA — within the IHCE framework); (d) generating completely anonymized public-health statistics; (e) suggesting ICD diagnosis codes to the professional from the clinical notes, with the artificial-intelligence model described in §1.3.

It is expressly prohibited to use the data for marketing, sale to third parties, creation of migration profiles, or any purpose of migration control or deportation.

## 4. Access and disclosure

**4.1.** Within the platform, access to a child's medical history is limited to: physicians and nurses of the participating health organizations, within their clinical scope, who may consult a history registered by another organization to provide continuity of care between care points; administrators of each organization, to find a child whose device was lost or damaged; and technical staff of Guane Enterprises SAS exclusively for support and maintenance, with audit recording of any access. Every consultation by health personnel and administrators is also recorded, with the user, their organization and the date and time.

**4.2.** Guarantee of non-disclosure to migration authorities: the child's data will not be shared with migration, police, or border-control authorities, nor used for any migration-control or deportation purpose. This guarantee applies unless a competent Colombian judicial authority issues a duly reasoned court order, in which case the guardian will be informed to the extent permitted by law.

## 5. Security measures

In compliance with Article 17 of Law 1581 of 2012: encryption in transit (HTTPS, TLS 1.2 or higher); encryption at rest (AES-256, Google Cloud SQL); role-based access control; to open a minor's record by scanning their device, the platform also asks for the registered guardian device and compares its serial number (searching by document and the emergency access in §8 do not ask for it, and are recorded); audit records (masked identifier, organization, device reference, timestamp); user accounts managed by each organization; credential management through Google Secret Manager (no password or cryptographic key in source code); centralized logs in Google Cloud Logging and an audit record of every access to the FHIR store; automated incident alerts are being implemented.

## 6. Data retention

| Data type | Retention period | Regulatory basis |
|---|---|---|
| Electronic medical history | Minimum 15 years from last care | Res. 1995/1999 (as amended by Res. 839/2017) and Res. 2654/2019, Ministry of Health |
| Consent record | Minimum 5 years from signature | Art. 17g, Law 1581 of 2012 |
| Access audit logs | Minimum 5 years | Art. 17g, Law 1581 of 2012 |
| Anonymized statistics | Indefinite (outside Law 1581) | N/A |

Upon expiry, data is deleted through a certified, irreversible deletion procedure, carried out by the Data Controller.

## 7. Rights of data subjects and their representatives

Under Law 1581 of 2012, legal guardians may, at any time and free of charge, exercise the rights of access (10 business days), update and rectification (15 business days), deletion (30 business days, subject to legally required clinical-record retention), revocation of authorization (access block within 15 business days and definitive deletion of identifiable data within 30 business days, carried out manually by Guane Enterprises SAS technical staff, who record who did it and when; with written confirmation to the legal guardian, printed or through the health professional), information on the use given to the child's data, proof of the granted authorization (Art. 8b — a copy of the authorization is given whenever the legal guardian requests it, printed or through the health professional at the care point), and complaint before the SIC (www.sic.gov.co or 01800-910165). Requests: contact@guane.com.co.

Revoking authorization never affects the child's right to receive emergency medical care. Fully anonymized, irreversible statistics may be retained for public-health purposes.

## 8. Access in medical emergencies

Article 10, literal c, of Law 1581 of 2012 permits processing without prior authorization in cases of medical or health emergency, in concurrence with Article 6, literal b, which allows processing sensitive data when necessary to safeguard the vital interest of the data subject and they are physically or legally incapacitated. If a child arrives at a care point without an adult companion, unconscious or in life-threatening danger, health personnel may consult the history to verify critical allergies, review vaccination, or identify contraindications. In such cases the professional may open the history without the guardian device: offline, through the app's emergency access, stating the reason; or online, by searching for the child by their document. Each access is recorded with the professional's identifier, their organization, the date and time, and the reason given.

## 9. Changes to this Policy

Modifications will be notified at least 30 days in advance to the registered email or through the care point where the child was registered. Any future modification must pass the project's documented internal legal-review process. The current version is published at https://guane-hwb.github.io/health-without-borders/legal/privacy-policy/ (English) and https://guane-hwb.github.io/health-without-borders/legal/privacy-policy-es/ (Spanish) and, from their next version, the mobile and web applications show it in full when the authorization is given.

## 10. Regulatory framework

Political Constitution of Colombia (Arts. 15, 44) · Law 1581 of 2012 · Decree 1074 of 2015, Ch. 25 · External Circular 002 of 2015 (SIC) · Resolutions 1995/1999 and 2654/2019 · Law 2015 of 2020 (IHCE) · Resolution 866 of 2021 · Resolution 1888 of 2025 (RDA/IHCE, HL7 FHIR R4) · Law 23 of 1981 · Law 1098 of 2006 · Resolution 839 of 2017 · Law 527 of 1999 and Decree 2364 of 2012 · Privacy Guidelines of the UNICEF Innovation Fund, Contract 43450748.

## 11. Effective date and database validity

This policy is in force as of 17 December 2026, consolidating the policy content published in v1.3. The platform's databases remain valid while the purposes described in §3 subsist; once fulfilled, data is subject to the retention periods and certified-deletion regime of §6 and of the Data Retention Policy. (Element required by Decree 1074 of 2015, Art. 2.2.2.25.3.1.)
''';

/// The Privacy Policy v1.0 in Spanish, as Markdown.
const String kPrivacyPolicyEs = r'''
# Política de Privacidad — Política de Tratamiento de Datos Personales

**Health Without Borders** · Versión 1.0 (edición independiente) — vigente desde el 17 de diciembre de 2026

**Propósito de este documento:** Describir las condiciones bajo las cuales Guane Enterprises SAS trata datos personales — incluidos datos sensibles de salud de niños, niñas y adolescentes — a través de la plataforma Health Without Borders, en cumplimiento de la Ley 1581 de 2012 y normas relacionadas.

## 1. Responsable del Tratamiento, Oficial de Protección de Datos y Encargado

**1.1.** Responsable del Tratamiento: Guane Enterprises SAS, CL 67 52 20, Complejo Ruta N, OF 1040, Medellín, Antioquia, Colombia. Consultas: contact@guane.com.co — Asunto: "Datos Personales — Health Without Borders". Teléfono: +57 315 567 5665.

**1.2.** Oficial de Protección de Datos: Guane Enterprises SAS ha designado un Oficial de Protección de Datos responsable de todas las solicitudes relacionadas con el tratamiento de datos personales en la plataforma, en línea con la Circular Externa 002 de 2015 de la SIC sobre datos de niños, niñas y adolescentes. Contacto: contact@guane.com.co — Asunto: "Datos Personales de Menores — Health Without Borders". Tiempos de respuesta: 10 días hábiles para consultas, 15 días hábiles para reclamos (prorrogables con aviso previo al solicitante, Arts. 14–15, Ley 1581 de 2012).

**1.3.** Encargado del Tratamiento técnico: Google LLC (Google Cloud Platform), región us-central1 (Iowa, EE. UU.). Esta transferencia internacional se realiza al amparo del artículo 26 de la Ley 1581 de 2012, soportada en el Data Processing Addendum (DPA) suscrito entre Guane Enterprises SAS y Google LLC. Los datos se almacenan con cifrado AES-256 en reposo. En la misma región, Google LLC también procesa, con su modelo de inteligencia artificial Gemini (Vertex AI), las notas clínicas de cada consulta y las descripciones de condiciones crónicas y antecedentes familiares, para sugerir los códigos de diagnóstico CIE; las notas se envían tal como fueron escritas, y la plataforma guarda solo los códigos que el modelo devuelve. El titular puede solicitar copia del instrumento de protección escribiendo a contact@guane.com.co.

## 2. Datos que tratamos

Los datos de salud son datos sensibles conforme al artículo 5 de la Ley 1581 de 2012; su tratamiento requiere autorización explícita, y la autorización nunca es condición para que un menor reciba atención médica de emergencia. Sin la autorización, un menor solo puede registrarse en los casos de urgencia médica del §8. El tratamiento de datos de niños, niñas y adolescentes respeta sus derechos prevalentes y su interés superior (Art. 44, Constitución Política; Art. 7, Ley 1581 de 2012; Ley 1098 de 2006): se realiza con la autorización del representante legal, y los menores de 12 años o más son escuchados y otorgan su asentimiento conforme a su autonomía progresiva, según consta en el instrumento de consentimiento.

**2.1.** Datos del menor: nombre completo y fecha de nacimiento; país de origen (usado para adaptar los esquemas internacionales de vacunación); número de documento de identidad si está disponible (no obligatorio); el número de serie del dispositivo NFC — código técnico que cualquier lector NFC puede leer y que no es secreto: solo permite encontrar el registro a usuarios autenticados de la plataforma, y constituye dato personal en los términos de la Ley 1581 de 2012 (no es dato biométrico y no contiene información médica directa); historia médica (diagnósticos CIE-10/CIE-11, antecedentes de enfermedad, antecedentes personales y familiares); registro de vacunación (fecha, dosis, lugar); alergias identificadas con tipo de reacción y severidad; datos físicos (peso, talla, grupo sanguíneo); y, como datos sensibles opcionales que pide el Resumen Digital de Atención en Salud (Resolución 1888 de 2025), pertenencia y comunidad étnica, discapacidad e identidad de género.

**2.2.** Datos del representante legal / guardián: nombre completo; parentesco con el menor; número de teléfono de contacto; tipo y número de documento de identidad (opcional); correo electrónico (opcional); la firma manuscrita de la autorización; y el número de serie del dispositivo NFC del cuidador. Del segundo cuidador, si lo hay: nombre y teléfono.

**2.3.** No se recolectan: datos biométricos, geolocalización en tiempo real ni información financiera.

**2.4.** Estadísticas anonimizadas: la plataforma puede generar estadísticas de salud pública completamente anonimizadas, sin posibilidad de reidentificación; dichos datos quedan fuera del ámbito de la Ley 1581 de 2012.

## 3. Finalidades del tratamiento

Los datos se usan exclusivamente para: (a) garantizar la continuidad de la atención médica del menor a lo largo del corredor migratorio, permitiendo que cualquier punto de atención autorizado consulte su historia médica previa; (b) prevenir la duplicación de vacunas ya administradas y la administración de medicamentos a los que el menor tenga alergia conocida; (c) facilitar la interoperabilidad de datos clínicos entre las organizaciones de salud participantes, en alineación con el estándar HL7 FHIR R4 establecido por la Resolución 1888 de 2025 (Resumen Digital de Atención en Salud — RDA — en el marco de la IHCE); (d) generar estadísticas de salud pública completamente anonimizadas; (e) sugerir al profesional los códigos de diagnóstico CIE a partir de las notas clínicas, con el modelo de inteligencia artificial descrito en el §1.3.

Está expresamente prohibido usar los datos para mercadeo, venta a terceros, creación de perfiles migratorios o cualquier finalidad de control migratorio o deportación.

## 4. Acceso y divulgación

**4.1.** Dentro de la plataforma, el acceso a la historia médica del menor está limitado a: médicos y enfermeros/as de las organizaciones de salud participantes, dentro de su ámbito clínico, que pueden consultar la historia registrada por otra organización para dar continuidad a la atención entre puntos de atención; administradores de cada organización, para buscar a un menor cuyo dispositivo se perdió o dañó; y personal técnico de Guane Enterprises SAS exclusivamente para tareas de soporte y mantenimiento, con registro de auditoría de todo acceso. Cada consulta del personal de salud y de los administradores también queda registrada, con el usuario, su organización y la fecha y hora.

**4.2.** Garantía de no entrega a autoridades migratorias: los datos del menor no se compartirán con autoridades de migración, policía o control fronterizo, ni se usarán para ninguna finalidad de control migratorio o deportación. Esta garantía aplica salvo que una autoridad judicial colombiana competente emita una orden judicial debidamente motivada, caso en el cual se informará al representante legal en la medida permitida por la ley.

## 5. Medidas de seguridad

En cumplimiento del artículo 17 de la Ley 1581 de 2012: cifrado en tránsito (HTTPS, TLS 1.2 o superior); cifrado en reposo (AES-256, Google Cloud SQL); control de acceso basado en roles; para abrir la historia de un menor escaneando su dispositivo, la plataforma pide también el dispositivo del cuidador registrado y compara su número de serie (la búsqueda por documento y el acceso de emergencia del §8 no lo piden, y quedan registrados); registros de auditoría (identificador enmascarado, organización, referencia de dispositivo, marca de tiempo); cuentas de usuario administradas por cada organización; gestión de credenciales mediante Google Secret Manager (ninguna contraseña ni llave criptográfica en el código fuente); registros centralizados en Google Cloud Logging y registro de auditoría de cada acceso al almacén FHIR; las alertas automáticas de incidentes están en implementación.

## 6. Retención de datos

| Tipo de dato | Período de retención | Base normativa |
|---|---|---|
| Historia clínica electrónica | Mínimo 15 años desde la última atención | Res. 1995 de 1999 (mod. Res. 839 de 2017) y Res. 2654 de 2019, Ministerio de Salud |
| Registro de consentimiento | Mínimo 5 años desde la firma | Art. 17g, Ley 1581 de 2012 |
| Logs de auditoría de acceso | Mínimo 5 años | Art. 17g, Ley 1581 de 2012 |
| Estadísticas anonimizadas | Indefinido (fuera de la Ley 1581) | N/A |

Al expirar el período, los datos se eliminan mediante un procedimiento de borrado certificado e irreversible, que ejecuta el Responsable del Tratamiento.

## 7. Derechos de los titulares y de sus representantes

Conforme a la Ley 1581 de 2012, los representantes legales pueden ejercer en cualquier momento y de forma gratuita los derechos de acceso (10 días hábiles), actualización y rectificación (15 días hábiles), supresión (30 días hábiles, sujeta a los períodos legales de conservación de la historia clínica), revocatoria de la autorización (bloqueo de acceso en máximo 15 días hábiles y eliminación definitiva de los datos identificables en máximo 30 días hábiles, que ejecuta manualmente el personal técnico de Guane Enterprises SAS dejando constancia de quién y cuándo; con confirmación escrita al representante legal, impresa o a través del profesional de salud), información sobre el uso dado a los datos del menor, prueba de la autorización otorgada (Art. 8b — la copia de la autorización se entrega cuando el representante legal la solicite, impresa o a través del profesional de salud del punto de atención), y queja ante la SIC (www.sic.gov.co o 01800-910165). Solicitudes: contact@guane.com.co.

Revocar la autorización nunca afecta el derecho del menor a recibir atención médica de emergencia. Podrán conservarse estadísticas completamente anonimizadas e irreversibles con fines de salud pública.

## 8. Acceso en situaciones de emergencia médica

El artículo 10, literal c, de la Ley 1581 de 2012 permite el tratamiento sin autorización previa en casos de urgencia médica o sanitaria, en concurrencia con el artículo 6, literal b, que permite tratar datos sensibles cuando es necesario para salvaguardar el interés vital del titular y este se encuentra física o jurídicamente incapacitado. Si un menor llega a un punto de atención sin acompañante adulto, inconsciente o en peligro vital, el personal de salud puede consultar su historia para verificar alergias críticas, revisar el esquema de vacunación o identificar contraindicaciones relevantes. En esos casos el profesional puede abrir la historia sin el dispositivo del cuidador: sin conexión, con el acceso de emergencia de la aplicación, indicando el motivo; o en línea, buscando al menor por su documento. Cada acceso queda registrado con el identificador del profesional, su organización, la fecha y hora y el motivo indicado.

## 9. Cambios a esta Política

Las modificaciones se notificarán con al menos 30 días de antelación al correo registrado o a través del punto de atención donde se registró al menor. Toda modificación futura debe pasar por el proceso de revisión legal interna documentada del proyecto. La versión vigente está publicada en https://guane-hwb.github.io/health-without-borders/legal/privacy-policy-es/ (español) y https://guane-hwb.github.io/health-without-borders/legal/privacy-policy/ (inglés) y, a partir de su próxima versión, la aplicación móvil y la aplicación web la muestran completa al otorgar la autorización.

## 10. Marco normativo

Constitución Política de Colombia (Arts. 15 y 44) · Ley 1581 de 2012 · Decreto 1074 de 2015, Cap. 25 · Circular Externa 002 de 2015 (SIC) · Resoluciones 1995 de 1999 y 2654 de 2019 · Ley 2015 de 2020 (IHCE) · Resolución 866 de 2021 · Resolución 1888 de 2025 (RDA/IHCE, HL7 FHIR R4) · Ley 23 de 1981 · Ley 1098 de 2006 · Resolución 839 de 2017 · Ley 527 de 1999 y Decreto 2364 de 2012 · Lineamientos de privacidad del UNICEF Innovation Fund, Contrato 43450748.

## 11. Vigencia de la política y de las bases de datos

Esta política rige desde el 17 de diciembre de 2026 y consolida el contenido publicado en la v1.3. Las bases de datos de la plataforma permanecen vigentes mientras subsistan las finalidades descritas en la §3; cumplidas estas, los datos quedan sujetos a los períodos de retención y al régimen de borrado certificado de la §6 y de la Política de Retención de Datos. (Elemento exigido por el Decreto 1074 de 2015, Art. 2.2.2.25.3.1.)
''';
