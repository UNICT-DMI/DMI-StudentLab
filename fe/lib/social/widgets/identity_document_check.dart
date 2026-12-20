// Blocca richieste e file che riguardano documenti d'identità (carta d'identità, passaporto, patente,
// codice fiscale, anche scritto per intero…). Lo stesso controllo c'è sul server: BE/services/student_verification.py.

const String identityDocumentMessage =
    "Non si possono chiedere né inviare documenti d'identità (carta d'identità, passaporto, "
    "patente, codice fiscale…). Per la verifica basta il certificato d'iscrizione o il libretto.";

final RegExp _identity = RegExp(
  [
    r"\bcart[ae] (d |di |de )?identita\b", r"\bcartaidentita\b", r"\bcarta id\b",
    r"\bdocument[oi] (d |di )?identita\b", r"\bdocument[oi] (d |di )?riconoscimento\b", r"\bdoc identita\b",
    r"\bpassaport[oi]\b", r"\bpatent[ei]( di guida)?\b", r"\bcodice fiscale\b", r"\bcodicefiscale\b",
    r"\btessera sanitaria\b", r"\bpermesso di soggiorno\b", r"\bcie\b", r"\bspid\b",
    r"\bidentity card\b", r"\bid card\b", r"\bpassport\b", r"\bdriving licen[cs]e\b", r"\bdriver s licen[cs]e\b",
  ].join('|'),
);

const Map<String, String> _accents = <String, String>{
  'à': 'a', 'á': 'a', 'è': 'e', 'é': 'e', 'ì': 'i', 'í': 'i', 'ò': 'o', 'ó': 'o', 'ù': 'u', 'ú': 'u',
};

String _normalize(String text) {
  String value = text.toLowerCase().replaceAll(RegExp(r"[’‘'`´_\-./\\]+"), ' ');
  _accents.forEach((String from, String to) => value = value.replaceAll(from, to));
  return value.replaceAll(RegExp(r'\s+'), ' ').trim();
}

// Codice fiscale scritto per intero (anche con omocodia).
final RegExp _fiscalCode = RegExp(
    r'(?<![a-z0-9])[a-z]{6}[0-9lmnpqrstuv]{2}[a-z][0-9lmnpqrstuv]{2}[a-z][0-9lmnpqrstuv]{3}[a-z](?![a-z0-9])');

bool mentionsIdentityDocument(String? text) =>
    text != null && (_identity.hasMatch(_normalize(text)) || _fiscalCode.hasMatch(text.toLowerCase()));
