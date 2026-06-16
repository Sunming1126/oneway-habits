# -*- coding: utf-8 -*-
import json

# Update ES ARB
with open(r"E:\bigwork\screen reminder and chatbill\lib\l10n\app_es.arb", "r", encoding="utf-8") as f:
    es = json.load(f)
es["navJournal"] = "Notas"
es["journalTab"] = "Notas"
es["activityTab"] = "Actividad"
es["journalEmpty"] = "Sin entradas de diario"
es["journalHint"] = "Mantén pulsado el mic para grabar tu diario"
with open(r"E:\bigwork\screen reminder and chatbill\lib\l10n\app_es.arb", "w", encoding="utf-8") as f:
    json.dump(es, f, ensure_ascii=False, indent=2)
print("ES ARB updated")

# Update JA ARB
with open(r"E:\bigwork\screen reminder and chatbill\lib\l10n\app_ja.arb", "r", encoding="utf-8") as f:
    ja = json.load(f)
ja["navJournal"] = "ノート"
ja["journalTab"] = "ノート"
ja["activityTab"] = "アクティビティ"
ja["journalEmpty"] = "ノートがありません"
ja["journalHint"] = "マイクを長押しして音声入力"
with open(r"E:\bigwork\screen reminder and chatbill\lib\l10n\app_ja.arb", "w", encoding="utf-8") as f:
    json.dump(ja, f, ensure_ascii=False, indent=2)
print("JA ARB updated")
