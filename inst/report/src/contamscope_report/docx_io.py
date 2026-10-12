"""Read and write a .docx in memory, keeping the zip entry order and compression."""
import copy
import posixpath
import urllib.parse
import zipfile
from dataclasses import dataclass

from lxml import etree

DOCUMENT = "word/document.xml"


@dataclass
class Docx:
    infos: list   # zipfile.ZipInfo, original order
    parts: dict   # part name -> bytes
    root: object  # parsed word/document.xml root


def read_docx(path):
    with zipfile.ZipFile(path) as z:
        infos = z.infolist()
        parts = {i.filename: z.read(i.filename) for i in infos}
    if DOCUMENT not in parts:
        raise ValueError(f"{path}: not a Word document (no {DOCUMENT})")
    root = etree.fromstring(parts[DOCUMENT], etree.XMLParser(huge_tree=True))
    return Docx(infos, parts, root)


def copy_docx(doc):
    return Docx(list(doc.infos), dict(doc.parts), copy.deepcopy(doc.root))


def serialise(root):
    return etree.tostring(root, xml_declaration=True, encoding="UTF-8", standalone=True)


def write_docx(doc, path):
    parts = dict(doc.parts)
    parts[DOCUMENT] = serialise(doc.root)
    with zipfile.ZipFile(path, "w") as z:
        for info in doc.infos:
            z.writestr(info, parts[info.filename], compress_type=info.compress_type)


RELS = "word/_rels/document.xml.rels"


def image_part(doc, rel_id):
    """Zip part name of the image that relationship `rel_id` of the main document points to."""
    rels = etree.fromstring(doc.parts[RELS])
    for rel in rels:
        if rel.get("Id") == rel_id:
            if rel.get("TargetMode") == "External":
                raise ValueError("the image is linked, not embedded, and cannot be swapped")
            target = urllib.parse.unquote(rel.get("Target"))
            return target.lstrip("/") if target.startswith("/") else posixpath.normpath(posixpath.join("word", target))
    raise ValueError(f"relationship {rel_id} not found")
