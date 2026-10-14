"""Builds a small report with the structures the round tools must handle (no real data)."""
import io
import struct
import zlib

import docx
import pytest
from docx.shared import RGBColor

from contamscope_report.ooxml import XML, el

AUTHOR = "Test Author"
EARLIER = "2026-01-01T00:00:00Z"
ROUND_AUTHOR = "Julio Test"
ROUND_DATE = "2026-10-09T12:00:00Z"


def tiny_png(rgb=(255, 0, 0)):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\x00" + bytes(rgb))) + chunk(b"IEND", b""))


def build_report(path):
    d = docx.Document()
    d.add_heading("Results", level=1)
    p = d.add_paragraph()
    for s in ["The cur", "ves flatten well ", "before the depth cut-off."]:   # a word split across runs
        p.add_run(s)
    p = d.add_paragraph()
    p.add_run("Tissue signal versus control signal: ")
    p.add_run("Escherichia").italic = True
    p.add_run(" is more abundant in the controls.")
    p = d.add_paragraph()                                                   # an earlier tracked insertion
    p.add_run("Earlier text ")
    ins = el("ins", id=900, author=AUTHOR, date=EARLIER)
    r, t = el("r"), el("t")
    t.text = "inserted by the author earlier"
    t.set(XML + "space", "preserve")
    r.append(t)
    ins.append(r)
    p._p.append(ins)
    p.add_run(" ends here.")
    p = d.add_paragraph()
    p.add_run("Biological interpretation: oral taxa may be resident.").font.color.rgb = RGBColor(0xFF, 0, 0)
    d.add_paragraph("Plain interpretation paragraph to recolour.")
    d.add_paragraph("The strategies are compared in Table 6.")
    d.add_paragraph("Table 6. Strategies for contaminant removal.")
    rows = [["Strategy", "Rule", "Note"], ["A", "remove control genera", "none"],
            ["B", "as A, applied to both platforms", "with the current references"], ["C", "as B", "pending"]]
    tbl = d.add_table(rows=4, cols=3)
    for i, row in enumerate(rows):
        for j, text in enumerate(row):
            tbl.cell(i, j).text = text
    d.add_picture(io.BytesIO(tiny_png()))
    d.add_paragraph("Figure 3. Rarefaction curves.")
    d.add_paragraph("Redundant bullet to delete.")
    d.add_paragraph("The the the repeated word.")
    d.save(path)
    return path


@pytest.fixture
def report(tmp_path):
    return build_report(tmp_path / "report_round1.docx")
