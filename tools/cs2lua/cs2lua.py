#!/usr/bin/env python3
"""
EVOL Engine — Transpilador C# -> Lua (tools/cs2lua/cs2lua.py)
Convierte scripts C# estilo Unity (subclases de MonoBehaviour) a Lua limpio y legible
dirigido a `src/engine/unity_api/` (LuaJIT / LÖVE 11.5).

Uso:
  python tools/cs2lua/cs2lua.py scripts/ShadowStalker.cs -o scripts_gen/ShadowStalker.lua
  python tools/cs2lua/cs2lua.py scripts/ -o scripts_gen/
  python tools/cs2lua/cs2lua.py scripts/ -o scripts_gen/ --watch
"""

from __future__ import annotations

import argparse
import os
import re
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import List, Optional, Set, Tuple


# ---------------------------------------------------------------------------
# 1. Lexer
# ---------------------------------------------------------------------------

@dataclass
class Token:
    kind: str
    value: str
    line: int
    col: int


KEYWORDS = {
    "using", "namespace", "public", "private", "protected", "internal",
    "static", "readonly", "const", "abstract", "sealed", "override", "virtual",
    "class", "struct", "void", "var", "new", "return", "yield",
    "if", "else", "while", "for", "foreach", "in", "break", "continue",
    "true", "false", "null", "this", "ref", "out",
}

PRIMITIVE_TYPES = {
    "void", "bool", "int", "float", "double", "string", "object",
    "var", "IEnumerator", "Vector2", "Color", "Transform", "GameObject",
    "TriggerZone", "Coroutine", "RaycastHit2D", "MonoBehaviour",
}

MULTI_OPS = [
    "==", "!=", "<=", ">=", "&&", "||", "++", "--", "+=", "-=", "*=", "/=", "=>"
]

SINGLE_CHARS = set("+-*/%=<>!&|?:;,.(){}[]")


class ParseError(Exception):
    def __init__(self, msg: str, line: int = 0, col: int = 0, filename: str = ""):
        loc = f"{filename}:{line}:{col}: " if filename else f"{line}:{col}: "
        super().__init__(f"{loc}{msg}")
        self.line = line
        self.col = col


def tokenize(source: str, filename: str = "") -> List[Token]:
    tokens: List[Token] = []
    i = 0
    n = len(source)
    line = 1
    col = 1

    while i < n:
        ch = source[i]

        # Whitespace
        if ch in " \t\r":
            i += 1
            col += 1
            continue
        if ch == "\n":
            i += 1
            line += 1
            col = 1
            continue

        # Line comment
        if ch == "/" and i + 1 < n and source[i + 1] == "/":
            while i < n and source[i] != "\n":
                i += 1
            continue

        # Block comment
        if ch == "/" and i + 1 < n and source[i + 1] == "*":
            i += 2
            col += 2
            while i + 1 < n and not (source[i] == "*" and source[i + 1] == "/"):
                if source[i] == "\n":
                    line += 1
                    col = 1
                else:
                    col += 1
                i += 1
            i += 2
            col += 2
            continue

        # String literal
        if ch == '"':
            start_col = col
            i += 1
            col += 1
            buf = ['"']
            while i < n and source[i] != '"':
                if source[i] == "\\" and i + 1 < n:
                    buf.append(source[i])
                    buf.append(source[i + 1])
                    i += 2
                    col += 2
                else:
                    buf.append(source[i])
                    i += 1
                    col += 1
            if i >= n:
                raise ParseError("Cadena sin cerrar", line, start_col, filename)
            buf.append('"')
            i += 1
            col += 1
            tokens.append(Token("STRING", "".join(buf), line, start_col))
            continue

        # Number literal (supports 120f, 0.5f, 1e-5)
        if ch.isdigit() or (ch == "." and i + 1 < n and source[i + 1].isdigit()):
            start_col = col
            m = re.match(r"\d+(?:\.\d+)?(?:[eE][+-]?\d+)?[fFdD]?", source[i:])
            assert m is not None
            raw = m.group(0)
            i += len(raw)
            col += len(raw)
            num = raw.rstrip("fFdD")
            tokens.append(Token("NUMBER", num, line, start_col))
            continue

        # Identifier / Keyword
        if ch.isalpha() or ch == "_":
            start_col = col
            m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", source[i:])
            assert m is not None
            word = m.group(0)
            i += len(word)
            col += len(word)
            kind = "KW" if word in KEYWORDS else "IDENT"
            tokens.append(Token(kind, word, line, start_col))
            continue

        # Two-char operators
        two = source[i:i + 2]
        if two in MULTI_OPS:
            tokens.append(Token("OP", two, line, col))
            i += 2
            col += 2
            continue

        # Single char
        if ch in SINGLE_CHARS:
            tokens.append(Token("OP", ch, line, col))
            i += 1
            col += 1
            continue

        raise ParseError(f"Carácter inesperado '{ch}'", line, col, filename)

    tokens.append(Token("EOF", "", line, col))
    return tokens


# ---------------------------------------------------------------------------
# 2. AST Nodes
# ---------------------------------------------------------------------------

@dataclass
class FieldDecl:
    name: str
    type_name: str
    is_public: bool
    is_static: bool
    init_expr: Optional[object] = None


@dataclass
class ParamDecl:
    name: str
    type_name: str
    is_ref: bool = False


@dataclass
class MethodDecl:
    name: str
    return_type: str
    params: List[ParamDecl]
    body: List[object]
    is_static: bool = False


@dataclass
class ClassDecl:
    name: str
    base_name: Optional[str]
    fields: List[FieldDecl] = field(default_factory=list)
    methods: List[MethodDecl] = field(default_factory=list)


# ---------------------------------------------------------------------------
# 3. Parser
# ---------------------------------------------------------------------------

class Parser:
    def __init__(self, tokens: List[Token], filename: str = ""):
        self.tokens = tokens
        self.pos = 0
        self.filename = filename

    def peek(self, offset: int = 0) -> Token:
        idx = min(self.pos + offset, len(self.tokens) - 1)
        return self.tokens[idx]

    def match(self, kind: str, value: Optional[str] = None) -> Optional[Token]:
        t = self.peek()
        if t.kind == kind and (value is None or t.value == value):
            self.pos += 1
            return t
        return None

    def expect(self, kind: str, value: Optional[str] = None) -> Token:
        t = self.peek()
        if t.kind == kind and (value is None or t.value == value):
            self.pos += 1
            return t
        expected = f"{kind}('{value}')" if value else kind
        raise ParseError(f"Se esperaba {expected}, se encontró {t.kind}('{t.value}')", t.line, t.col, self.filename)

    def parse_file(self) -> List[ClassDecl]:
        classes: List[ClassDecl] = []
        while self.peek().kind != "EOF":
            if self.match("KW", "using"):
                while not self.match("OP", ";"):
                    self.pos += 1
                continue
            if self.match("KW", "namespace"):
                while self.peek().value not in ("{", ";") and self.peek().kind != "EOF":
                    self.pos += 1
                if self.match("OP", "{"):
                    while not self.match("OP", "}") and self.peek().kind != "EOF":
                        classes.append(self.parse_class())
                else:
                    self.match("OP", ";")
                continue
            classes.append(self.parse_class())
        return classes

    def parse_modifiers(self) -> Set[str]:
        mods: Set[str] = set()
        while self.peek().kind == "KW" and self.peek().value in {
            "public", "private", "protected", "internal", "static",
            "readonly", "const", "abstract", "sealed", "override", "virtual",
        }:
            mods.add(self.peek().value)
            self.pos += 1
        return mods

    def parse_type_name(self) -> str:
        t = self.peek()
        if t.kind not in ("IDENT", "KW"):
            raise ParseError(f"Se esperaba un tipo, se encontró '{t.value}'", t.line, t.col, self.filename)
        self.pos += 1
        name = t.value
        # Generics e.g. List<int>
        if self.match("OP", "<"):
            inner = [self.parse_type_name()]
            while self.match("OP", ","):
                inner.append(self.parse_type_name())
            self.expect("OP", ">")
            name = f"{name}<{','.join(inner)}>"
        # Array suffix e.g. Vector2[]
        if self.peek().value == "[" and self.peek(1).value == "]":
            self.pos += 2
            name += "[]"
        return name

    def parse_class(self) -> ClassDecl:
        self.parse_modifiers()
        if not (self.match("KW", "class") or self.match("KW", "struct")):
            t = self.peek()
            raise ParseError(f"Se esperaba 'class' o 'struct', se encontró '{t.value}'", t.line, t.col, self.filename)
        name = self.expect("IDENT").value
        base_name = None
        if self.match("OP", ":"):
            base_name = self.expect("IDENT").value
            while self.match("OP", ","):
                self.expect("IDENT")
        self.expect("OP", "{")
        cls = ClassDecl(name=name, base_name=base_name)
        while not self.match("OP", "}") and self.peek().kind != "EOF":
            mods = self.parse_modifiers()
            type_name = self.parse_type_name()
            member_name = self.expect("IDENT").value
            if self.match("OP", "("):
                params = self.parse_params()
                self.expect("OP", ")")
                body = self.parse_block()
                cls.methods.append(MethodDecl(
                    name=member_name,
                    return_type=type_name,
                    params=params,
                    body=body,
                    is_static=("static" in mods),
                ))
            else:
                init_expr = None
                if self.match("OP", "="):
                    init_expr = self.parse_expr()
                self.expect("OP", ";")
                cls.fields.append(FieldDecl(
                    name=member_name,
                    type_name=type_name,
                    is_public=("public" in mods),
                    is_static=("static" in mods),
                    init_expr=init_expr,
                ))
        return cls

    def parse_params(self) -> List[ParamDecl]:
        params: List[ParamDecl] = []
        if self.peek().value == ")":
            return params
        while True:
            is_ref = bool(self.match("KW", "ref") or self.match("KW", "out"))
            tname = self.parse_type_name()
            pname = self.expect("IDENT").value
            if self.match("OP", "="):
                self.parse_expr()  # default param ignored at signature level
            params.append(ParamDecl(name=pname, type_name=tname, is_ref=is_ref))
            if not self.match("OP", ","):
                break
        return params

    def parse_block(self) -> List[object]:
        self.expect("OP", "{")
        stmts: List[object] = []
        while not self.match("OP", "}") and self.peek().kind != "EOF":
            stmts.append(self.parse_stmt())
        return stmts

    def is_var_decl_ahead(self) -> bool:
        t0 = self.peek(0)
        t1 = self.peek(1)
        if t0.kind == "KW" and t0.value == "var" and t1.kind == "IDENT":
            return True
        if t0.kind == "IDENT" and t1.kind == "IDENT":
            return True
        # Type[] name
        if t0.kind == "IDENT" and t1.value == "[" and self.peek(2).value == "]" and self.peek(3).kind == "IDENT":
            return True
        return False

    def parse_stmt(self) -> object:
        t = self.peek()
        if t.value == "{":
            return ("block", self.parse_block())
        if self.match("KW", "if"):
            self.expect("OP", "(")
            cond = self.parse_expr()
            self.expect("OP", ")")
            then_b = self.parse_block() if self.peek().value == "{" else [self.parse_stmt()]
            else_b = None
            if self.match("KW", "else"):
                if self.peek().kind == "KW" and self.peek().value == "if":
                    else_b = [self.parse_stmt()]
                elif self.peek().value == "{":
                    else_b = self.parse_block()
                else:
                    else_b = [self.parse_stmt()]
            return ("if", cond, then_b, else_b)

        if self.match("KW", "while"):
            self.expect("OP", "(")
            cond = self.parse_expr()
            self.expect("OP", ")")
            body = self.parse_block() if self.peek().value == "{" else [self.parse_stmt()]
            return ("while", cond, body)

        if self.match("KW", "for"):
            self.expect("OP", "(")
            init = None
            if self.peek().value != ";":
                if self.is_var_decl_ahead():
                    init = self.parse_var_decl(consume_semi=False)
                else:
                    init = ("expr", self.parse_expr())
            self.expect("OP", ";")
            cond = None if self.peek().value == ";" else self.parse_expr()
            self.expect("OP", ";")
            step = None if self.peek().value == ")" else self.parse_expr()
            self.expect("OP", ")")
            body = self.parse_block() if self.peek().value == "{" else [self.parse_stmt()]
            return ("for", init, cond, step, body)

        if self.match("KW", "foreach"):
            self.expect("OP", "(")
            _tname = self.parse_type_name()
            var_name = self.expect("IDENT").value
            self.expect("KW", "in")
            iterable = self.parse_expr()
            self.expect("OP", ")")
            body = self.parse_block() if self.peek().value == "{" else [self.parse_stmt()]
            return ("foreach", var_name, iterable, body)

        if self.match("KW", "yield"):
            if self.match("KW", "return"):
                expr = self.parse_expr()
                self.expect("OP", ";")
                return ("yield_return", expr)
            if self.match("KW", "break"):
                self.expect("OP", ";")
                return ("return", None)

        if self.match("KW", "return"):
            if self.match("OP", ";"):
                return ("return", None)
            expr = self.parse_expr()
            self.expect("OP", ";")
            return ("return", expr)

        if self.match("KW", "break"):
            self.expect("OP", ";")
            return ("break",)

        if self.is_var_decl_ahead():
            return self.parse_var_decl(consume_semi=True)

        expr = self.parse_expr()
        self.expect("OP", ";")
        return ("expr", expr)

    def parse_var_decl(self, consume_semi: bool = True) -> object:
        tname = self.parse_type_name()
        vname = self.expect("IDENT").value
        init = None
        if self.match("OP", "="):
            init = self.parse_expr()
        if consume_semi:
            self.expect("OP", ";")
        return ("var", tname, vname, init)

    # --- Expressions (precedence climbing) ---
    def parse_expr(self) -> object:
        return self.parse_assignment()

    def parse_assignment(self) -> object:
        # Lambda: () => expr
        if self.peek().value == "(" and self.peek(1).value == ")" and self.peek(2).value == "=>":
            self.pos += 3
            body = self.parse_expr()
            return ("lambda", [], body)

        left = self.parse_ternary()
        if self.peek().kind == "OP" and self.peek().value in ("=", "+=", "-=", "*=", "/="):
            op = self.peek().value
            self.pos += 1
            right = self.parse_assignment()
            return ("assign", op, left, right)
        return left

    def parse_ternary(self) -> object:
        cond = self.parse_or()
        if self.match("OP", "?"):
            t_expr = self.parse_expr()
            self.expect("OP", ":")
            f_expr = self.parse_ternary()
            return ("ternary", cond, t_expr, f_expr)
        return cond

    def parse_or(self) -> object:
        left = self.parse_and()
        while self.match("OP", "||"):
            left = ("bin", "||", left, self.parse_and())
        return left

    def parse_and(self) -> object:
        left = self.parse_eq()
        while self.match("OP", "&&"):
            left = ("bin", "&&", left, self.parse_eq())
        return left

    def parse_eq(self) -> object:
        left = self.parse_rel()
        while self.peek().value in ("==", "!="):
            op = self.peek().value
            self.pos += 1
            left = ("bin", op, left, self.parse_rel())
        return left

    def parse_rel(self) -> object:
        left = self.parse_add()
        while self.peek().value in ("<", "<=", ">", ">="):
            op = self.peek().value
            self.pos += 1
            left = ("bin", op, left, self.parse_add())
        return left

    def parse_add(self) -> object:
        left = self.parse_mul()
        while self.peek().value in ("+", "-"):
            op = self.peek().value
            self.pos += 1
            left = ("bin", op, left, self.parse_mul())
        return left

    def parse_mul(self) -> object:
        left = self.parse_unary()
        while self.peek().value in ("*", "/", "%"):
            op = self.peek().value
            self.pos += 1
            left = ("bin", op, left, self.parse_unary())
        return left

    def parse_unary(self) -> object:
        if self.peek().value in ("!", "-", "+"):
            op = self.peek().value
            self.pos += 1
            return ("unary", op, self.parse_unary())
        if self.match("KW", "ref") or self.match("KW", "out"):
            return ("ref", self.parse_unary())
        return self.parse_postfix()

    def parse_postfix(self) -> object:
        expr = self.parse_primary()
        while True:
            if self.match("OP", "."):
                member = self.expect("IDENT").value
                # Generic method call e.g. GetComponent<Hero>()
                generic_arg = None
                if self.peek().value == "<" and self.peek(1).kind == "IDENT" and self.peek(2).value == ">" and self.peek(3).value == "(":
                    self.pos += 1
                    generic_arg = self.expect("IDENT").value
                    self.expect("OP", ">")
                expr = ("member", expr, member, generic_arg)
            elif self.match("OP", "("):
                args: List[object] = []
                if self.peek().value != ")":
                    args.append(self.parse_expr())
                    while self.match("OP", ","):
                        args.append(self.parse_expr())
                self.expect("OP", ")")
                expr = ("call", expr, args)
            elif self.match("OP", "["):
                idx = self.parse_expr()
                self.expect("OP", "]")
                expr = ("index", expr, idx)
            elif self.peek().value in ("++", "--"):
                op = self.peek().value
                self.pos += 1
                expr = ("post_inc", op, expr)
            else:
                break
        return expr

    def parse_primary(self) -> object:
        t = self.peek()
        if self.match("NUMBER"):
            return ("num", t.value)
        if self.match("STRING"):
            return ("str", t.value)
        if self.match("KW", "true"):
            return ("bool", "true")
        if self.match("KW", "false"):
            return ("bool", "false")
        if self.match("KW", "null"):
            return ("null",)
        if self.match("KW", "this"):
            return ("this",)
        if self.match("KW", "new"):
            tname = self.parse_type_name()
            if tname.endswith("[]"):
                items: List[object] = []
                if self.match("OP", "{"):
                    if self.peek().value != "}":
                        items.append(self.parse_expr())
                        while self.match("OP", ","):
                            if self.peek().value == "}":
                                break
                            items.append(self.parse_expr())
                    self.expect("OP", "}")
                return ("array_lit", items)
            self.expect("OP", "(")
            args: List[object] = []
            if self.peek().value != ")":
                args.append(self.parse_expr())
                while self.match("OP", ","):
                    args.append(self.parse_expr())
            self.expect("OP", ")")
            return ("new", tname, args)
        if self.match("OP", "("):
            expr = self.parse_expr()
            self.expect("OP", ")")
            return ("paren", expr)
        if t.kind == "IDENT":
            self.pos += 1
            generic_arg = None
            if self.peek().value == "<" and self.peek(1).kind == "IDENT" and self.peek(2).value == ">" and self.peek(3).value == "(":
                self.pos += 1
                generic_arg = self.expect("IDENT").value
                self.expect("OP", ">")
            return ("ident", t.value, generic_arg)

        raise ParseError(f"Expresión inesperada '{t.value}'", t.line, t.col, self.filename)


# ---------------------------------------------------------------------------
# 4. Lua Emitter
# ---------------------------------------------------------------------------

INSTANCE_METHODS = {
    "Translate", "Rotate", "LookAt2D", "SetParent",
    "SetActive", "AddComponent", "GetComponent", "TryGetComponent", "GetComponents",
    "CompareTag", "HasTag", "AddTag", "RemoveTag",
    "SetFloat", "SetInt", "SetBool", "SetTrigger", "ResetTrigger", "GetFloat", "GetInt", "GetBool",
    "Normalize", "Set", "Clone", "Scale",
    "StartCoroutine", "StopCoroutine", "StopAllCoroutines",
    "Invoke", "CancelInvoke", "SetEnabled",
}

UNITY_BUILTINS = {
    "Mathf", "Vector2", "Time", "Color", "Random", "LayerMask",
    "GameObject", "MonoBehaviour", "Input", "Physics2D", "Debug",
    "WaitForSeconds", "WaitForSecondsRealtime", "WaitUntil", "WaitWhile",
}

BASE_SELF_MEMBERS = {
    "transform", "gameObject", "enabled",
    "StartCoroutine", "StopCoroutine", "StopAllCoroutines",
    "Invoke", "CancelInvoke", "GetComponent", "AddComponent", "TryGetComponent", "SetEnabled",
}


class LuaEmitter:
    def __init__(self, source_path: str):
        self.source_path = source_path
        self.lines: List[str] = []
        self.indent = 0
        self.class_fields: Set[str] = set()
        self.class_methods: Set[str] = set()
        self.locals_stack: List[Set[str]] = []

    def emit(self, line: str = "") -> None:
        if line:
            self.lines.append(("  " * self.indent) + line)
        else:
            self.lines.append("")

    def is_local(self, name: str) -> bool:
        return any(name in scope for scope in self.locals_stack)

    def emit_classes(self, classes: List[ClassDecl]) -> str:
        self.emit(f"-- Auto-generado por EVOL cs2lua desde {self.source_path}")
        self.emit('local Evol = require("src.engine.unity_api")')
        for mod in [
            "MonoBehaviour", "Vector2", "Mathf", "Time", "Color", "Random", "LayerMask",
            "GameObject", "Input", "Physics2D", "Debug",
            "WaitForSeconds", "WaitForSecondsRealtime", "WaitUntil", "WaitWhile",
        ]:
            self.emit(f"local {mod} = Evol.{mod}")
        self.emit()

        last_name = None
        for cls in classes:
            last_name = cls.name
            self.emit_class(cls)
            self.emit()

        if last_name:
            self.emit(f"return {last_name}")
        return "\n".join(self.lines) + "\n"

    def emit_class(self, cls: ClassDecl) -> None:
        self.class_fields = {f.name for f in cls.fields}
        self.class_methods = {m.name for m in cls.methods}

        self.emit(f'local {cls.name} = MonoBehaviour.define("{cls.name}", {{')
        self.indent += 1
        for f in cls.fields:
            val = self.emit_expr(f.init_expr) if f.init_expr is not None else self.default_for_type(f.type_name)
            self.emit(f"{f.name} = {val},")
        self.indent -= 1
        self.emit("})")
        self.emit()

        for m in cls.methods:
            self.emit_method(cls.name, m)
            self.emit()

    def default_for_type(self, tname: str) -> str:
        if tname in ("int", "float", "double"):
            return "0"
        if tname == "bool":
            return "false"
        if tname == "string":
            return '""'
        if tname == "Vector2":
            return "Vector2.zero"
        if tname == "Color":
            return "Color.white"
        if tname.endswith("[]"):
            return "{}"
        return "nil"

    def emit_method(self, cls_name: str, m: MethodDecl) -> None:
        sep = "." if m.is_static else ":"
        pnames = [p.name for p in m.params]
        self.emit(f"function {cls_name}{sep}{m.name}({', '.join(pnames)})")
        self.indent += 1
        self.locals_stack.append(set(pnames))
        for stmt in m.body:
            self.emit_stmt(stmt)
        self.locals_stack.pop()
        self.indent -= 1
        self.emit("end")

    def emit_stmt(self, stmt: object) -> None:
        kind = stmt[0]
        if kind == "block":
            self.locals_stack.append(set())
            for s in stmt[1]:
                self.emit_stmt(s)
            self.locals_stack.pop()
        elif kind == "var":
            _, tname, vname, init = stmt
            self.locals_stack[-1].add(vname)
            val = self.emit_expr(init) if init is not None else self.default_for_type(tname)
            self.emit(f"local {vname} = {val}")
        elif kind == "expr":
            e = stmt[1]
            if e[0] == "assign":
                _, op, lhs, rhs = e
                l_code = self.emit_expr(lhs)
                r_code = self.emit_expr(rhs)
                if op == "=":
                    self.emit(f"{l_code} = {r_code}")
                else:
                    arith = op[0]
                    self.emit(f"{l_code} = {l_code} {arith} ({r_code})")
            elif e[0] == "post_inc":
                _, op, target = e
                t_code = self.emit_expr(target)
                arith = "+" if op == "++" else "-"
                self.emit(f"{t_code} = {t_code} {arith} 1")
            else:
                self.emit(self.emit_expr(e))
        elif kind == "return":
            _, expr = stmt
            if expr is None:
                self.emit("return")
            else:
                self.emit(f"return {self.emit_expr(expr)}")
        elif kind == "yield_return":
            _, expr = stmt
            self.emit(f"coroutine.yield({self.emit_expr(expr)})")
        elif kind == "break":
            self.emit("break")
        elif kind == "if":
            _, cond, then_b, else_b = stmt
            self.emit(f"if {self.emit_expr(cond)} then")
            self.indent += 1
            self.locals_stack.append(set())
            for s in then_b:
                self.emit_stmt(s)
            self.locals_stack.pop()
            self.indent -= 1
            if else_b is not None:
                self.emit("else")
                self.indent += 1
                self.locals_stack.append(set())
                for s in else_b:
                    self.emit_stmt(s)
                self.locals_stack.pop()
                self.indent -= 1
            self.emit("end")
        elif kind == "while":
            _, cond, body = stmt
            self.emit(f"while {self.emit_expr(cond)} do")
            self.indent += 1
            self.locals_stack.append(set())
            for s in body:
                self.emit_stmt(s)
            self.locals_stack.pop()
            self.indent -= 1
            self.emit("end")
        elif kind == "for":
            _, init, cond, step, body = stmt
            self.emit("do")
            self.indent += 1
            self.locals_stack.append(set())
            if init is not None:
                self.emit_stmt(init)
            cond_code = self.emit_expr(cond) if cond is not None else "true"
            self.emit(f"while {cond_code} do")
            self.indent += 1
            for s in body:
                self.emit_stmt(s)
            if step is not None:
                self.emit_stmt(("expr", step))
            self.indent -= 1
            self.emit("end")
            self.locals_stack.pop()
            self.indent -= 1
            self.emit("end")
        elif kind == "foreach":
            _, vname, iterable, body = stmt
            self.emit(f"for _, {vname} in ipairs({self.emit_expr(iterable)}) do")
            self.indent += 1
            self.locals_stack.append({vname})
            for s in body:
                self.emit_stmt(s)
            self.locals_stack.pop()
            self.indent -= 1
            self.emit("end")

    def is_string_expr(self, expr: object) -> bool:
        if expr[0] == "str":
            return True
        if expr[0] == "bin" and expr[1] == "+":
            return self.is_string_expr(expr[2]) or self.is_string_expr(expr[3])
        return False

    def emit_expr(self, expr: object) -> str:
        kind = expr[0]
        if kind == "num":
            return expr[1]
        if kind == "str":
            return expr[1]
        if kind == "bool":
            return expr[1]
        if kind == "null":
            return "nil"
        if kind == "this":
            return "self"
        if kind == "paren":
            return f"({self.emit_expr(expr[1])})"
        if kind == "ref":
            return self.emit_expr(expr[1])
        if kind == "lambda":
            _, params, body = expr
            return f"function({', '.join(params)}) return {self.emit_expr(body)} end"
        if kind == "array_lit":
            items = [self.emit_expr(it) for it in expr[1]]
            return "{ " + ", ".join(items) + " }"
        if kind == "new":
            _, tname, args = expr
            a_str = ", ".join(self.emit_expr(a) for a in args)
            if tname in ("WaitForSeconds", "WaitForSecondsRealtime", "WaitUntil", "WaitWhile"):
                return f"{tname}({a_str})"
            return f"{tname}.new({a_str})"
        if kind == "ident":
            _, name, _gen = expr
            if self.is_local(name) or name in UNITY_BUILTINS:
                return name
            if name in self.class_fields or name in BASE_SELF_MEMBERS:
                return f"self.{name}"
            return name
        if kind == "member":
            _, obj, member, _gen = expr
            o_code = self.emit_expr(obj)
            if member == "Length" or member == "Count":
                return f"#{o_code}"
            return f"{o_code}.{member}"
        if kind == "index":
            _, obj, idx = expr
            return f"{self.emit_expr(obj)}[({self.emit_expr(idx)}) + 1]"
        if kind == "unary":
            _, op, val = expr
            if op == "!":
                return f"(not {self.emit_expr(val)})"
            return f"({op}{self.emit_expr(val)})"
        if kind == "bin":
            _, op, left, right = expr
            if op == "+" and (self.is_string_expr(left) or self.is_string_expr(right)):
                l_s = self.emit_expr(left) if left[0] == "str" else f"tostring({self.emit_expr(left)})"
                r_s = self.emit_expr(right) if right[0] == "str" else f"tostring({self.emit_expr(right)})"
                return f"({l_s} .. {r_s})"
            op_map = {"!=": "~=", "&&": "and", "||": "or"}
            lua_op = op_map.get(op, op)
            return f"({self.emit_expr(left)} {lua_op} {self.emit_expr(right)})"
        if kind == "ternary":
            _, cond, t_expr, f_expr = expr
            return f"(({self.emit_expr(cond)}) and ({self.emit_expr(t_expr)}) or ({self.emit_expr(f_expr)}))"
        if kind == "call":
            return self.emit_call(expr[1], expr[2])
        if kind == "assign":
            _, op, lhs, rhs = expr
            return f"{self.emit_expr(lhs)} = {self.emit_expr(rhs)}"
        raise RuntimeError(f"Nodo de expresión no soportado: {kind}")

    def emit_call(self, callee: object, args: List[object]) -> str:
        # Special case: StartCoroutine(Method(args)) -> self:StartCoroutine(function() self:Method(args) end)
        if callee[0] == "ident" and callee[1] == "StartCoroutine" and len(args) == 1 and args[0][0] == "call":
            inner = self.emit_expr(args[0])
            return f"self:StartCoroutine(function() {inner} end)"

        # Direct call inside class: Foo(args) or GetComponent<T>()
        if callee[0] == "ident":
            _, name, generic_arg = callee
            a_list = [self.emit_expr(a) for a in args]
            if generic_arg:
                if name in ("GetComponent", "TryGetComponent"):
                    a_list.insert(0, f'"{generic_arg}"')
                else:
                    a_list.insert(0, generic_arg)
            if name in self.class_methods or name in BASE_SELF_MEMBERS:
                return f"self:{name}({', '.join(a_list)})"
            return f"{name}({', '.join(a_list)})"

        # Member call: obj.Method(args) or obj.GetComponent<T>()
        if callee[0] == "member":
            _, obj, member, generic_arg = callee
            o_code = self.emit_expr(obj)
            a_list = [self.emit_expr(a) for a in args]
            if generic_arg:
                if member in ("GetComponent", "TryGetComponent"):
                    a_list.insert(0, f'"{generic_arg}"')
                else:
                    a_list.insert(0, generic_arg)
            is_static_builtin = (obj[0] == "ident" and obj[1] in UNITY_BUILTINS)
            use_colon = (not is_static_builtin) and (member in INSTANCE_METHODS or member in self.class_methods)
            sep = ":" if use_colon else "."
            return f"{o_code}{sep}{member}({', '.join(a_list)})"

        return f"{self.emit_expr(callee)}({', '.join(self.emit_expr(a) for a in args)})"


# ---------------------------------------------------------------------------
# 5. CLI & Transpile API
# ---------------------------------------------------------------------------

def transpile_source(source: str, source_name: str = "<memory>") -> str:
    tokens = tokenize(source, source_name)
    parser = Parser(tokens, source_name)
    classes = parser.parse_file()
    emitter = LuaEmitter(source_name)
    return emitter.emit_classes(classes)


def transpile_file(src: Path, dst: Path) -> None:
    text = src.read_text(encoding="utf-8")
    lua_code = transpile_source(text, str(src).replace("\\", "/"))
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(lua_code, encoding="utf-8")


def transpile_path(input_path: Path, output_path: Path) -> List[Tuple[Path, Path]]:
    compiled: List[Tuple[Path, Path]] = []
    if input_path.is_file():
        dst = output_path if output_path.suffix == ".lua" else output_path / (input_path.stem + ".lua")
        transpile_file(input_path, dst)
        compiled.append((input_path, dst))
    else:
        for cs_file in sorted(input_path.rglob("*.cs")):
            rel = cs_file.relative_to(input_path)
            dst = output_path / rel.with_suffix(".lua")
            transpile_file(cs_file, dst)
            compiled.append((cs_file, dst))
    return compiled


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="EVOL Engine C# -> Lua transpiler")
    ap.add_argument("input", help="Archivo .cs o carpeta de scripts C#")
    ap.add_argument("-o", "--output", required=True, help="Archivo .lua o carpeta destino")
    ap.add_argument("--watch", action="store_true", help="Observa cambios y retranspila automáticamente")
    args = ap.parse_args(argv)

    inp = Path(args.input)
    out = Path(args.output)
    if not inp.exists():
        print(f"[ERROR] No existe la ruta de entrada: {inp}", file=sys.stderr)
        return 1

    def run_once() -> int:
        try:
            pairs = transpile_path(inp, out)
            for s, d in pairs:
                print(f"[cs2lua] OK  {s} -> {d}")
            return 0
        except ParseError as exc:
            print(f"[cs2lua] ERROR {exc}", file=sys.stderr)
            return 2

    rc = run_once()
    if not args.watch:
        return rc

    print(f"[cs2lua] Observando cambios en {inp} (Ctrl+C para salir)...")
    mtimes = {}
    try:
        while True:
            files = [inp] if inp.is_file() else list(inp.rglob("*.cs"))
            changed = False
            for f in files:
                mt = f.stat().st_mtime
                if mtimes.get(f) != mt:
                    mtimes[f] = mt
                    changed = True
            if changed:
                run_once()
            time.sleep(0.35)
    except KeyboardInterrupt:
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
