"""Turns away slurs, explicit sexual words and threats wherever people type. Everyday swearing between friends is fine."""
import codecs
import re
import unicodedata

# Stored in ROT13 so the words themselves aren't spelled out in the code.
WORDS = set(codecs.decode("""
avttre avttn snttbg snt genaal xvxr fcvp puvax tbbx jrgonpx enturnq gbjryurnq cnxv orare pbba qlxr ergneq gneq
phag juber fyhg phzfubg oybjwbo unaqwbo evzwbo qvyqb tnatonat perneccvr qrrcguebng cbea cbeab uragnv
encr encvfg zbyrfg cnrqb crqb crqbcuvyr cnrqbcuvyr xlf anmv puvyqcbea
""", "rot13").split())
PHRASES = [codecs.decode(p, "rot13") for p in (
    "xvyy lbhefrys", "xvyy lbhe frys", "unat lbhefrys", "tb qvr", "unvy uvgyre", "uvgyre jnf evtug", "juvgr cbjre",
    "v jvyy xvyy lbh", "v zn xvyy lbh", "vz tbaan xvyy lbh", "v jvyy encr lbh", "fhpx zl qvpx", "fhpx zl pbpx", "puvyq cbea")]
SWAPS = str.maketrans("013457@$!", "oieastasi")


def objectionable(text):
    plain = "".join(c for c in unicodedata.normalize("NFKD", text.lower()) if not unicodedata.combining(c))
    for version in (plain, plain.translate(SWAPS)):
        version = version.replace("'", "").replace("’", "")
        version = re.sub(r"\b(?:[a-z][\s.*_-]+){2,}[a-z]\b", lambda m: re.sub(r"[^a-z]", "", m[0]), version)  # s p a c e d
        tokens = re.findall(r"[a-z]+", version)
        for t in tokens:
            for t in {t, re.sub(r"(.)\1{2,}", r"\1", t), re.sub(r"(.)\1{2,}", r"\1\1", t)}:  # stretched letters
                if {t, t.removesuffix("s"), t.removesuffix("es")} & WORDS:
                    return True
        joined = f" {' '.join(tokens)} "
        if any(f" {p} " in joined for p in PHRASES):
            return True
    return False
