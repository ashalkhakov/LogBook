#!/usr/bin/env python3
# Each input of the app's form views (the XIBs' <Name>Form controllers, as
# Tests/contract-check.py finds them) as its element's data asks
# (docs/FORMS.md, Inputs):
#
#   a reference, or a value of the model's list   a pop-up (or a picker)
#   a date (xsd:date)                              a date picker, days alone
#   a moment (xsd:dateTime)                        a date picker with the time
#   a number (xsd:decimal, xsd:integer)            a field with a number formatter,
#                                                  or a quantity's field
#   a yes or no (xsd:boolean)                      a checkbox
#
# and each with a hint (its tooltip bound to selection.hints.<element>, the
# hint the form's table has for it from its fact type's note; or a tooltip,
# or a field's placeholder, of its own) and the place its problems are said (a "problem-<element>" label in the same window:
# LBFormValues -showErrors:under:). Fails (exit 1) saying each input that is
# not so.
#
#   Tests/form-controls-check.py build/Model/Forms AppKit/MainWindow.xib ...
import os
import plistlib
import sys
import xml.etree.ElementTree as ET

VALUE_BINDINGS = ('value', 'selectedObject', 'selectedValue', 'selectedIndex', 'selectedTag')


def form_of(forms, controller):
    prefix = (controller.get('id') or '')[:-len('Form')]
    return prefix if os.path.exists('%s/%s.ormform' % (forms, prefix)) else 'Record' + (controller.get('objectClassName') or prefix)


def windows(root):
    """Each top-level window or view of the XIB, and the elements in it."""
    parents = {}
    for top in root.find('objects'):
        for e in top.iter():
            parents[e] = top
    return parents


def has_hint(control, element):
    for b in control.findall('connections/binding'):
        if b.get('name') == 'toolTip' and b.get('keyPath') == 'selection.hints.' + element['name']:
            return bool(element.get('hint'))
    if control.get('toolTip'):
        return True
    cell = control.find('*[@key="cell"]')
    return cell is not None and bool(cell.get('placeholderString'))


def kind_of(control):
    tag = control.tag
    if tag == 'datePicker':
        elements = control.find('*[@key="cell"]/datePickerElements')
        return 'moment' if elements is not None and elements.get('hour') == 'YES' else 'date'
    if tag == 'popUpButton':
        return 'choice'
    if tag == 'button':
        cell = control.find('buttonCell')
        return 'check' if cell is not None and cell.get('type') == 'check' else 'button'
    if tag == 'textField':
        cell = control.find('textFieldCell')
        if cell is not None and cell.find('numberFormatter') is not None:
            return 'number'
        if cell is not None and cell.find('dateFormatter') is not None:
            return 'date-text'
        if control.get('customClass', '').endswith('QuantityField'):
            return 'number'
        return 'text'
    if tag == 'customView' and 'Quantity' in (control.get('customClass') or ''):
        return 'number'  # a quantity's field: its number, and its unit beside it
    return tag


def wanted(element):
    t = element.get('type', '')
    if element.get('kind') == 'reference' or element.get('items'):
        return ('choice',)
    if t == 'xsd:date':
        return ('date',)
    if t == 'xsd:dateTime':
        return ('moment',)
    if t in ('xsd:decimal', 'xsd:integer', 'xsd:int', 'xsd:long', 'xsd:double'):
        return ('number',)
    if t == 'xsd:boolean':
        return ('check',)
    return ('text',)


def check_xib(xib, forms, problems):
    root = ET.parse(xib).getroot()
    top_of = windows(root)
    problem_labels = {}
    for e in root.iter():
        ident = e.get('identifier') or ''
        if ident.startswith('problem-'):
            problem_labels.setdefault(top_of.get(e), set()).update(ident[len('problem-'):].split('-'))
    controls = []
    for owner in root.iter():
        for b in owner.findall('connections/binding'):
            controls.append((owner, b.get('destination'), b.get('name'), b.get('keyPath') or ''))
    for controller in root.iter('objectController'):
        cid = controller.get('id') or ''
        if not cid.endswith('Form'):
            continue
        name = form_of(forms, controller)
        path = '%s/%s.ormform' % (forms, name)
        if not os.path.exists(path):
            continue
        form = plistlib.load(open(path, 'rb'))
        for element in form.get('elements', []):
            if element.get('role') != 'entered':
                continue
            el = element['name']
            bound = [o for o, d, b, p in controls if d == cid and b in VALUE_BINDINGS and p == 'selection.' + el]
            if not bound:
                continue  # a reference shown and chosen in a picker (selection.<el>.<key>): contract-check's
            for control in bound:
                where = '%s: %s %s (%s, %s)' % (os.path.basename(xib), name, el, control.get('id'), element.get('type'))
                kind = kind_of(control)
                if kind not in wanted(element) and not (kind == 'number' and 'choice' in wanted(element)):
                    problems.append('%s: a %s control, where its data wants %s' % (where, kind, ' or '.join(wanted(element))))
                if not has_hint(control, element):
                    problems.append('%s: no hint' % where)
                if el not in problem_labels.get(top_of.get(control), set()):
                    problems.append('%s: no problem-%s label to say what is wrong with it' % (where, el))


def main(forms, xibs):
    problems = []
    for xib in xibs:
        check_xib(xib, forms, problems)
    for p in problems:
        print('form-controls-check: ' + p)
    print('form-controls-check: %d inputs not as their data asks' % len(problems))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2:]))
