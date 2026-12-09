@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## SeqCraft (Zetra Purple > Biology): DNA and protein sequence tools for FASTA text.
## Length, GC content, base counts, reverse complement, transcription, translation in three frames,
## open reading frames and motif search.

# Standard genetic code, codon order T C A G (first, second, third base).
const CODONS := "FFLLSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG"
const BASES := "TCAG"

var _in: TextEdit
var _out: TextEdit
var _motif: LineEdit
var _path: LineEdit


func _get_id() -> String:
	return "seqcraft"


func _get_title() -> String:
	return "SeqCraft"


func _get_icon_name() -> String:
	return "Script"


func _register() -> void:
	var r0 := _hflow()
	_label(r0, "FASTA file")
	_path = _edit(r0, "", "res://sequence.fasta")
	_btn(r0, "Load", _load_file)
	_in = TextEdit.new()
	_in.custom_minimum_size = Vector2(0, 110)
	_in.text = ">example\nATGGCCATTGTAATGGGCCGCTGAAAGGGTGCCCGATAG"
	add_child(_in)
	var r1 := _hflow()
	_btn(r1, "Summary", _summary)
	_btn(r1, "Reverse complement", _revcomp)
	_btn(r1, "Transcribe (RNA)", _transcribe)
	_btn(r1, "Translate (3 frames)", _translate)
	_btn(r1, "Find ORFs", _orfs)
	var r2 := _hflow()
	_label(r2, "Motif")
	_motif = _edit(r2, "ATG", "ATG or a regex like GA[AT]TC")
	_btn(r2, "Find", _find)
	_out = TextEdit.new()
	_out.editable = false
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_out)
	_make_status()
	_summary()


func _load_file() -> void:
	if not FileAccess.file_exists(_path.text):
		_say("That file does not exist.")
		return
	_in.text = FileAccess.get_file_as_string(_path.text)
	_summary()


func _seq() -> String:
	var out := ""
	for line in _in.text.split("\n"):
		if line.begins_with(">"):
			continue
		out += line.strip_edges().to_upper().replace(" ", "")
	return out


func _is_dna(s: String) -> bool:
	for c in s:
		if not "ACGTUN".contains(c):
			return false
	return not s.is_empty()


func _summary() -> void:
	var s := _seq()
	if s.is_empty():
		_out.text = "No sequence."
		return
	var counts := {}
	for c in s:
		counts[c] = int(counts.get(c, 0)) + 1
	var lines := PackedStringArray()
	lines.append("Length: %d" % s.length())
	if _is_dna(s):
		var gc := int(counts.get("G", 0)) + int(counts.get("C", 0))
		lines.append("GC content: %.1f%%" % (float(gc) / s.length() * 100.0))
		lines.append("Type: DNA/RNA")
	else:
		lines.append("Type: protein or mixed")
	var keys := counts.keys()
	keys.sort()
	for k in keys:
		lines.append("%s: %d (%.1f%%)" % [k, counts[k], float(counts[k]) / s.length() * 100.0])
	_out.text = "\n".join(lines)


func _complement(c: String) -> String:
	var map := {"A": "T", "T": "A", "G": "C", "C": "G", "U": "A", "N": "N"}
	return String(map.get(c, c))


func _rc(s: String) -> String:
	var out := ""
	for i in range(s.length() - 1, -1, -1):
		out += _complement(s[i])
	return out


func _revcomp() -> void:
	_out.text = _rc(_seq())


func _transcribe() -> void:
	_out.text = _seq().replace("T", "U")


func _translate_frame(s: String, frame: int) -> String:
	var out := ""
	var i := frame
	while i + 3 <= s.length():
		out += _codon(s.substr(i, 3))
		i += 3
	return out


func _codon(c: String) -> String:
	var t := c.replace("U", "T")
	var a := BASES.find(t[0])
	var b := BASES.find(t[1])
	var d := BASES.find(t[2])
	if a < 0 or b < 0 or d < 0:
		return "X"
	return CODONS[a * 16 + b * 4 + d]


func _translate() -> void:
	var s := _seq()
	if not _is_dna(s):
		_out.text = "This does not look like DNA."
		return
	var lines := PackedStringArray()
	for f in 3:
		lines.append("Frame %d: %s" % [f + 1, _translate_frame(s, f)])
	var r := _rc(s)
	for f in 3:
		lines.append("Reverse frame %d: %s" % [f + 1, _translate_frame(r, f)])
	lines.append("")
	lines.append("* means a stop codon.")
	_out.text = "\n".join(lines)


func _orfs() -> void:
	var s := _seq().replace("U", "T")
	if not _is_dna(s):
		_out.text = "This does not look like DNA."
		return
	var found: Array = []
	for strand in 2:
		var seq := s if strand == 0 else _rc(s)
		for f in 3:
			var i := f
			while i + 3 <= seq.length():
				if seq.substr(i, 3) == "ATG":
					var j := i
					var prot := ""
					var closed := false
					while j + 3 <= seq.length():
						var aa := _codon(seq.substr(j, 3))
						if aa == "*":
							closed = true
							break
						prot += aa
						j += 3
					if closed and prot.length() >= 10:
						found.append([prot.length(), "%s strand, frame %d, position %d: %s" % ["+" if strand == 0 else "-", f + 1, i + 1, prot]])
					i = j + 3 if closed else i + 3
				else:
					i += 3
	found.sort_custom(_longest)
	var lines := PackedStringArray()
	for item in found.slice(0, 20):
		lines.append(String(item[1]))
	_out.text = "ORFs of 10 or more amino acids (longest first):\n" + ("\n".join(lines) if not lines.is_empty() else "none found")


func _longest(a: Array, b: Array) -> bool:
	return int(a[0]) > int(b[0])


func _find() -> void:
	var s := _seq()
	var m := _motif.text.strip_edges().to_upper()
	if m == "" or s == "":
		return
	var re := RegEx.new()
	if re.compile(m) != OK:
		_out.text = "That motif is not a valid pattern."
		return
	var hits := re.search_all(s)
	var lines := PackedStringArray()
	for h in hits.slice(0, 100):
		lines.append("position %d: %s" % [h.get_start() + 1, h.get_string()])
	_out.text = "%d match(es)\n%s" % [hits.size(), "\n".join(lines)]
