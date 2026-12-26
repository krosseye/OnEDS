# formats/

One document per file format, written in plain English. Use [`_template.md`](_template.md).

Rules:
- Describe layouts as tables of fields with confidence tags.
- Describe algorithms as numbered steps in prose, never as transcribed code.
- Small byte sequences we construct ourselves are fine as examples. Bytes cut
  from game files are not.
- Note which release (its key, e.g. `ds-eur-r0`) a statement applies to.
