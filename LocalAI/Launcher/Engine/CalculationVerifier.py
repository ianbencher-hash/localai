#!/usr/bin/env python3
"""Deterministic calculation verifier for LocalAI. Standard library only; never evaluates code."""
from __future__ import annotations
import argparse
import json
import re
import sys
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation, getcontext
from pathlib import Path
from typing import Any

getcontext().prec = 34
VERSION = "1.1.0"


@dataclass(frozen=True)
class Unit:
    name: str
    scale: Decimal
    dims: tuple[tuple[str, int], ...]


def _dims(**kwargs: int) -> tuple[tuple[str, int], ...]:
    return tuple(sorted((k, v) for k, v in kwargs.items() if v))


def _unit(name: str, scale: str, **dims: int) -> Unit:
    return Unit(name, Decimal(scale), _dims(**dims))


UNIT_ALIASES: dict[str, Unit] = {}

def _register(unit: Unit, *aliases: str) -> None:
    for alias in (unit.name, *aliases):
        UNIT_ALIASES[re.sub(r"\s+", "", alias.strip().lower())] = unit


# Base dimensions are deliberately abstract (volume, time, length, mass, conductivity, count).
_register(_unit("L", "1", volume=1), "l", "litre", "litres", "liter", "liters", "litre(s)", "liter(s)")
_register(_unit("mL", "0.001", volume=1), "ml", "millilitre", "milliliter", "millilitres", "milliliters")
_register(_unit("m3", "1000", volume=1), "m^3", "m³", "cubicmetre", "cubicmeter")
_register(_unit("min", "60", time=1), "minute", "minutes", "mins")
_register(_unit("s", "1", time=1), "sec", "second", "seconds")
_register(_unit("h", "3600", time=1), "hr", "hour", "hours")
_register(_unit("day", "86400", time=1), "d", "days")
_register(_unit("L/min", str(Decimal(1) / Decimal(60)), volume=1, time=-1), "l/min", "lpm", "litre/min", "litres/min", "liter/min", "liters/min", "litre/minute", "liter/minute")
_register(_unit("mL/min", str(Decimal("0.001") / Decimal(60)), volume=1, time=-1), "ml/min", "millilitre/min", "milliliter/min")
_register(_unit("L/h", str(Decimal(1) / Decimal(3600)), volume=1, time=-1), "l/hour", "litre/hour", "liter/hour", "litres/hour", "liters/hour")
_register(_unit("L/day", str(Decimal(1) / Decimal(86400)), volume=1, time=-1), "l/day", "litre/day", "liter/day", "litres/day", "liters/day")
_register(_unit("mm", "0.001", length=1), "millimetre", "millimeter")
_register(_unit("cm", "0.01", length=1), "centimetre", "centimeter")
_register(_unit("m", "1", length=1), "metre", "meter", "metres", "meters")
_register(_unit("km", "1000", length=1), "kilometre", "kilometer")
_register(_unit("mg", "0.001", mass=1), "milligram", "milligrams")
_register(_unit("g", "1", mass=1), "gram", "grams")
_register(_unit("kg", "1000", mass=1), "kilogram", "kilograms")
_register(_unit("uS/cm", "1", conductivity=1), "µs/cm", "μs/cm", "us/cm", "microsiemens/cm", "microsiemens/centimetre", "microsiemens/centimeter")
_register(_unit("1", "1"), "", "unitless", "dimensionless", "ratio")
_register(_unit("%", "0.01"), "percent", "percentage", "pct")
_register(_unit("count", "1", count=1), "people", "person", "items", "units")


def D(value: Any) -> Decimal:
    try:
        value = str(value).strip()
        if not value:
            raise ValueError("empty number")
        if "," in value and "." not in value:
            value = value.replace(",", ".")
        return Decimal(value)
    except (InvalidOperation, ValueError) as exc:
        raise ValueError(f"Invalid decimal value: {value!r}") from exc


def get_unit(name: str) -> Unit:
    key = re.sub(r"\s+", "", str(name or "").strip().lower())
    if key not in UNIT_ALIASES:
        raise ValueError(f"Unsupported unit {name!r}. Add an explicit unit definition; the verifier will not guess.")
    return UNIT_ALIASES[key]


@dataclass
class Quantity:
    value_base: Decimal
    low_base: Decimal
    high_base: Decimal
    unit: Unit

    @classmethod
    def from_json(cls, item: dict[str, Any]) -> "Quantity":
        if not isinstance(item, dict) or "value" not in item or "unit" not in item:
            raise ValueError("Each operand must contain value and unit fields.")
        unit = get_unit(str(item["unit"]))
        value = D(item["value"])
        uncertainty = D(item.get("uncertainty_abs", "0"))
        if uncertainty < 0:
            raise ValueError("uncertainty_abs cannot be negative")
        base = value * unit.scale
        spread = uncertainty * unit.scale
        return cls(base, base - spread, base + spread, unit)

    def as_output(self, output_unit: Unit) -> dict[str, str]:
        if self.unit.dims != output_unit.dims:
            raise ValueError(f"Result dimensions do not match requested unit {output_unit.name}.")
        value = self.value_base / output_unit.scale
        low = self.low_base / output_unit.scale
        high = self.high_base / output_unit.scale
        uncertainty = max(value - low, high - value)
        return {
            "value": _fmt(value),
            "unit": output_unit.name,
            "uncertainty_abs": _fmt(uncertainty),
            "interval_low": _fmt(low),
            "interval_high": _fmt(high),
        }


def _round(value: Decimal) -> Decimal:
    # Remove harmless finite-precision residue from compound-unit conversions.
    return value.quantize(Decimal("0.000000000001"))


def _fmt(value: Decimal) -> str:
    value = _round(value)
    if value == 0:
        return "0"
    s = format(value.normalize(), "f")
    return s.rstrip("0").rstrip(".") if "." in s else s


def _combine_dims(a: Unit, b: Unit, sign: int) -> tuple[tuple[str, int], ...]:
    dims = dict(a.dims)
    for k, v in b.dims:
        dims[k] = dims.get(k, 0) + sign * v
    return _dims(**dims)


def _calculate(operation: str, operands: list[Quantity]) -> Quantity:
    op = operation.lower().strip()
    if op in ("add", "subtract"):
        if len(operands) != 2:
            raise ValueError(f"{op} requires exactly two operands")
        a, b = operands
        if a.unit.dims != b.unit.dims:
            raise ValueError(f"Cannot {op} operands with different dimensions")
        if op == "add":
            return Quantity(a.value_base + b.value_base, a.low_base + b.low_base, a.high_base + b.high_base, a.unit)
        return Quantity(a.value_base - b.value_base, a.low_base - b.high_base, a.high_base - b.low_base, a.unit)
    if op == "multiply":
        if len(operands) < 2:
            raise ValueError("multiply requires at least two operands")
        result = operands[0]
        for nxt in operands[1:]:
            candidates = [result.low_base*nxt.low_base, result.low_base*nxt.high_base, result.high_base*nxt.low_base, result.high_base*nxt.high_base]
            result = Quantity(result.value_base*nxt.value_base, min(candidates), max(candidates), Unit("derived", result.unit.scale*nxt.unit.scale, _combine_dims(result.unit, nxt.unit, 1)))
        return result
    if op == "divide":
        if len(operands) != 2:
            raise ValueError("divide requires exactly two operands")
        a, b = operands
        if b.low_base <= 0 <= b.high_base:
            raise ValueError("Cannot divide by an interval that includes zero")
        candidates = [a.low_base/b.low_base, a.low_base/b.high_base, a.high_base/b.low_base, a.high_base/b.high_base]
        return Quantity(a.value_base/b.value_base, min(candidates), max(candidates), Unit("derived", a.unit.scale/b.unit.scale, _combine_dims(a.unit, b.unit, -1)))
    if op == "percent_change":
        if len(operands) != 2:
            raise ValueError("percent_change requires exactly two operands: old value, new value")
        old, new = operands
        if old.unit.dims != new.unit.dims:
            raise ValueError("percent_change operands must have matching dimensions")
        if old.low_base <= 0 <= old.high_base:
            raise ValueError("percent_change denominator interval includes zero")
        value = (new.value_base - old.value_base) / old.value_base
        candidates = [
            (n-o)/o for o in (old.low_base, old.high_base) for n in (new.low_base, new.high_base)
        ]
        return Quantity(value, min(candidates), max(candidates), get_unit("%"))
    if op == "convert":
        if len(operands) != 1:
            raise ValueError("convert requires exactly one operand")
        return operands[0]
    raise ValueError(f"Unsupported operation {operation!r}. Supported: add, subtract, multiply, divide, percent_change, convert.")


def verify_one(item: dict[str, Any]) -> dict[str, Any]:
    calc_id = str(item.get("id", "calculation"))
    label = str(item.get("label", calc_id))
    operation = str(item.get("operation", ""))
    try:
        operands_raw = item.get("operands")
        if not isinstance(operands_raw, list) or not operands_raw:
            raise ValueError("calculation requires a non-empty operands array")
        operands = [Quantity.from_json(x) for x in operands_raw]
        computed = _calculate(operation, operands)
        output_unit_name = str(item.get("result_unit", "")).strip()
        if not output_unit_name:
            raise ValueError("result_unit is required; the verifier will not guess how to display a derived unit")
        result_unit = get_unit(output_unit_name)
        result = computed.as_output(result_unit)
        expected_check = None
        if "expected_value" in item:
            expected_unit = get_unit(str(item.get("expected_unit", output_unit_name)))
            if expected_unit.dims != result_unit.dims:
                raise ValueError("expected_unit dimensions do not match result_unit")
            expected = D(item["expected_value"]) * expected_unit.scale
            actual = _round(computed.value_base)
            expected = _round(expected)
            tolerance_raw = item.get("tolerance_abs")
            if tolerance_raw is None:
                tolerance_base = Decimal("0")
            else:
                tolerance_value = D(tolerance_raw)
                if tolerance_value < 0:
                    raise ValueError("tolerance_abs cannot be negative.")
                tolerance_base = tolerance_value * result_unit.scale
            diff = _round(actual - expected)
            expected_check = {
                "provided_value": _fmt(D(item["expected_value"])),
                "provided_unit": expected_unit.name,
                "difference_from_calculated": _fmt(diff / result_unit.scale),
                "tolerance_abs": _fmt(tolerance_base / result_unit.scale),
                "status": "MATCH" if abs(diff) <= tolerance_base else "MISMATCH",
            }
        return {
            "id": calc_id,
            "label": label,
            "operation": operation,
            "status": "verified",
            "operands": [{"value": _fmt(D(x["value"])), "unit": get_unit(str(x["unit"])).name, "uncertainty_abs": _fmt(D(x.get("uncertainty_abs", "0")))} for x in operands_raw],
            "result": result,
            "expected_check": expected_check,
            "method": "Decimal arithmetic with explicit unit dimensions and conservative interval propagation",
            "interpretation": False,
            "causality_assessed": False,
            "source_quote": str(item.get("source_quote", "")),
            "notes": "Uncertainty intervals use worst-case bounds. No statistical independence or distribution is assumed.",
        }
    except Exception as exc:
        return {
            "id": calc_id,
            "label": label,
            "operation": operation,
            "status": "unsupported_or_invalid",
            "error": str(exc),
            "interpretation": False,
            "causality_assessed": False,
            "source_quote": str(item.get("source_quote", "")),
        }


def verify_plan(data: dict[str, Any]) -> dict[str, Any]:
    if not isinstance(data, dict) or int(data.get("schema_version", 0)) != 1:
        raise ValueError("Calculation plan must be a JSON object with schema_version=1")
    calculations = data.get("calculations")
    if not isinstance(calculations, list):
        raise ValueError("Calculation plan must contain a calculations array")
    results = [verify_one(x) for x in calculations]
    return {
        "schema_version": 1,
        "verifier_version": VERSION,
        "source_id": str(data.get("source_id", "")),
        "source_title": str(data.get("source_title", "")),
        "created_by": "LocalAI deterministic calculation verifier",
        "calculation_count": len(results),
        "verified_count": sum(1 for x in results if x["status"] == "verified"),
        "invalid_count": sum(1 for x in results if x["status"] != "verified"),
        "calculations": results,
        "scope": {
            "does_arithmetic": True,
            "checks_units": True,
            "propagates_uncertainty": "worst_case_interval",
            "interprets_causality": False,
            "selects_hypotheses": False,
            "extracts_calculation_claims_from_prose": False,
            "supports_source_grounded_extraction_candidates": True,
        },
    }



_NUMERIC_TOKEN_RE = re.compile(r"(?<![A-Za-z0-9_])[-+]?\d+(?:[,.]\d+)*(?![A-Za-z0-9_])")

def _normalise_source_fragment(text: str) -> str:
    return re.sub(r"\s+", " ", str(text or "").strip()).casefold()


def _normalise_numeric_token(token: str) -> Any:
    raw = str(token).strip()
    if not raw:
        return None
    if "," in raw and "." in raw:
        # In 1,234.56, commas are grouping separators.
        raw = raw.replace(",", "")
    elif "," in raw:
        parts = raw.split(",")
        if len(parts) > 1 and all(len(part) == 3 for part in parts[1:]) and len(parts[0].lstrip("+-")) in (1, 2, 3):
            raw = "".join(parts)
        else:
            raw = raw.replace(",", ".")
    try:
        return Decimal(raw)
    except InvalidOperation:
        return None


def _source_has_number(text: str, value: Any) -> bool:
    target = _normalise_numeric_token(str(value))
    if target is None:
        return False
    for match in _NUMERIC_TOKEN_RE.finditer(str(text or "")):
        candidate = _normalise_numeric_token(match.group(0))
        if candidate is not None and candidate == target:
            return True
    return False


def _source_has_unit(text: str, unit_name: str) -> bool:
    unit = get_unit(unit_name)
    source = str(text or "")
    # A dimensionless unit is permitted only when the source contains a literal
    # ratio/percentage or explicitly says unitless/dimensionless.
    aliases = [alias for alias, mapped in UNIT_ALIASES.items() if mapped == unit]
    aliases.sort(key=len, reverse=True)
    for alias in aliases:
        if not alias:
            continue
        if any(ch in alias for ch in "/^%µμ³"):
            pattern = r"(?<![A-Za-z0-9])" + re.escape(alias) + r"(?![A-Za-z0-9])"
            if re.search(pattern, source, flags=re.IGNORECASE):
                return True
            # Allow harmless whitespace around a slash in compound units.
            if "/" in alias:
                spaced = re.escape(alias).replace(r"/", r"\s*/\s*")
                if re.search(r"(?<![A-Za-z0-9])" + spaced + r"(?![A-Za-z0-9])", source, flags=re.IGNORECASE):
                    return True
        elif len(alias) <= 2 and alias.isalpha():
            if re.search(r"(?<![A-Za-z])" + re.escape(alias) + r"(?![A-Za-z])", source, flags=re.IGNORECASE):
                return True
        elif re.search(r"(?<![A-Za-z0-9])" + re.escape(alias) + r"(?![A-Za-z0-9])", source, flags=re.IGNORECASE):
            return True
    if unit.name == "1" and re.search(r"\b(unitless|dimensionless|ratio)\b", source, flags=re.IGNORECASE):
        return True
    return False


def _parse_extraction_json(raw: str) -> dict[str, Any]:
    text = str(raw or "").strip()
    # Permit a single ordinary fenced JSON block, but no prose around it.
    fenced = re.fullmatch(r"```(?:json)?\s*(.*?)\s*```", text, flags=re.IGNORECASE | re.DOTALL)
    if fenced:
        text = fenced.group(1).strip()
    data = json.loads(text)
    if not isinstance(data, dict) or int(data.get("schema_version", 0)) != 1:
        raise ValueError("Extraction output must be a JSON object with schema_version=1.")
    claims = data.get("claims")
    if not isinstance(claims, list):
        raise ValueError("Extraction output must contain a claims array.")
    unresolved = data.get("unresolved_claims", [])
    if not isinstance(unresolved, list):
        raise ValueError("unresolved_claims must be an array when present.")
    if len(claims) + len(unresolved) > 32:
        raise ValueError("Extraction returned more than 32 claims/unresolved items; reduce the extraction scope instead of silently clipping it.")
    return data


def verify_extracted_claims(source_text: str, extraction: dict[str, Any]) -> dict[str, Any]:
    """Verify model-proposed arithmetic candidates against explicit source literals.

    This function does not decide whether a proposed operation is semantically
    appropriate. It verifies that the quoted passage and literal operands are
    present, then performs deterministic arithmetic conditional on that proposal.
    """
    if not isinstance(source_text, str) or not source_text.strip():
        raise ValueError("Source text is empty.")
    claims = extraction.get("claims")
    unresolved_claims = extraction.get("unresolved_claims", [])
    if not isinstance(claims, list) or not isinstance(unresolved_claims, list) or len(claims) + len(unresolved_claims) > 32:
        raise ValueError("Claims plus unresolved_claims must be arrays containing no more than 32 entries total.")

    verified_items: list[dict[str, Any]] = []
    unresolved_items: list[dict[str, Any]] = []
    seen_ids: set[str] = set()
    source_number_tokens = [m.group(0) for m in _NUMERIC_TOKEN_RE.finditer(source_text)]

    for index, candidate in enumerate(claims, start=1):
        if not isinstance(candidate, dict):
            verified_items.append({"id": f"claim_{index}", "status": "unsupported_or_invalid", "error": "Claim entry is not a JSON object.", "interpretation": False})
            continue
        claim_id = str(candidate.get("id", f"claim_{index}"))[:80]
        if not re.fullmatch(r"[A-Za-z0-9_-]{1,80}", claim_id):
            claim_id = f"claim_{index}"
        if claim_id in seen_ids:
            verified_items.append({"id": claim_id, "status": "unsupported_or_invalid", "error": "Duplicate claim ID.", "interpretation": False})
            continue
        seen_ids.add(claim_id)
        label = str(candidate.get("label", claim_id))[:240]
        quote = str(candidate.get("source_quote", ""))
        operation_quote = str(candidate.get("operation_quote", ""))
        errors: list[str] = []
        normal_source = _normalise_source_fragment(source_text)
        normal_quote = _normalise_source_fragment(quote)
        normal_operation_quote = _normalise_source_fragment(operation_quote)
        if not normal_quote or normal_quote not in normal_source:
            errors.append("source_quote is not an exact contiguous quotation from the original input (whitespace/case normalised).")
        if not normal_operation_quote or normal_operation_quote not in normal_source:
            errors.append("operation_quote is not an exact contiguous quotation from the original input.")
        if normal_quote and normal_operation_quote and normal_operation_quote not in normal_quote:
            errors.append("operation_quote is not contained within source_quote.")

        operands_raw = candidate.get("operands")
        if not isinstance(operands_raw, list) or not operands_raw or len(operands_raw) > 8:
            errors.append("operands must be a non-empty array with no more than 8 entries.")
            operands_raw = []
        for operand_index, operand in enumerate(operands_raw, start=1):
            if not isinstance(operand, dict):
                errors.append(f"operand {operand_index} is not an object.")
                continue
            if "value" not in operand or "unit" not in operand:
                errors.append(f"operand {operand_index} must include value and unit.")
                continue
            if not _source_has_number(operation_quote, operand.get("value")):
                errors.append(f"operand {operand_index} value {operand.get('value')!r} is not present as a numeric literal in operation_quote.")
            try:
                if not _source_has_unit(operation_quote, str(operand.get("unit", ""))):
                    errors.append(f"operand {operand_index} unit {operand.get('unit')!r} is not explicitly present in operation_quote.")
            except Exception as exc:
                errors.append(f"operand {operand_index} has unsupported unit: {exc}")
            uncertainty = operand.get("uncertainty_abs", "0")
            try:
                if D(uncertainty) != 0 and not _source_has_number(operation_quote, uncertainty):
                    errors.append(f"operand {operand_index} uncertainty {uncertainty!r} is not present in operation_quote.")
            except Exception as exc:
                errors.append(f"operand {operand_index} has invalid uncertainty: {exc}")

        result_unit = str(candidate.get("result_unit", ""))
        if result_unit:
            try:
                if not _source_has_unit(quote, result_unit):
                    errors.append(f"result unit {result_unit!r} is not explicitly represented in source_quote; provide a source-grounded unit or leave the claim unsupported.")
            except Exception as exc:
                errors.append(f"result unit is unsupported: {exc}")
        else:
            errors.append("result_unit is missing.")

        tolerance_abs = candidate.get("tolerance_abs")
        if tolerance_abs is not None:
            try:
                if D(tolerance_abs) < 0:
                    errors.append("tolerance_abs cannot be negative.")
                if not _source_has_number(quote, tolerance_abs):
                    errors.append(f"tolerance_abs {tolerance_abs!r} is not present as a numeric literal in source_quote.")
            except Exception as exc:
                errors.append(f"tolerance_abs is invalid: {exc}")

        expected_value = candidate.get("expected_value")
        if expected_value is not None:
            if not _source_has_number(quote, expected_value):
                errors.append(f"expected_value {expected_value!r} is not present as a numeric literal in source_quote.")
            expected_unit = str(candidate.get("expected_unit", result_unit))
            try:
                if not _source_has_unit(quote, expected_unit):
                    errors.append(f"expected_unit {expected_unit!r} is not explicitly represented in source_quote.")
            except Exception as exc:
                errors.append(f"expected_unit is unsupported: {exc}")

        if errors:
            verified_items.append({
                "id": claim_id, "label": label, "operation": str(candidate.get("operation", "")),
                "status": "unsupported_or_invalid", "error": " ".join(errors),
                "source_quote": quote, "operation_quote": operation_quote,
                "source_validation": "FAIL", "semantic_relation_status": "NOT_ASSESSED",
                "interpretation": False, "causality_assessed": False,
            })
            continue

        # The calculation is executed only after every input literal and quote
        # has been source-grounded. The chosen relationship remains model-proposed.
        item = {
            "id": claim_id,
            "label": label,
            "operation": str(candidate.get("operation", "")),
            "operands": operands_raw,
            "result_unit": result_unit,
            "source_quote": quote,
        }
        if expected_value is not None:
            item["expected_value"] = expected_value
            item["expected_unit"] = candidate.get("expected_unit", result_unit)
            if candidate.get("tolerance_abs") is not None:
                item["tolerance_abs"] = candidate.get("tolerance_abs")
        computed = verify_one(item)
        computed["source_validation"] = "PASS_EXACT_QUOTE_AND_LITERAL_CHECK" if computed.get("status") == "verified" else "PASS_QUOTES_BUT_ARITHMETIC_UNSUPPORTED"
        computed["operation_quote"] = operation_quote
        computed["relationship_rationale"] = str(candidate.get("relationship_rationale", ""))[:500]
        computed["semantic_relation_status"] = "MODEL_PROPOSED_NOT_INDEPENDENTLY_VERIFIED"
        computed["interpretation"] = False
        computed["causality_assessed"] = False
        if computed.get("status") == "verified":
            check = computed.get("expected_check")
            computed["claim_status"] = check.get("status") if isinstance(check, dict) else "CALCULATED_NO_EXPLICIT_RESULT_CLAIM"
        else:
            computed["claim_status"] = "UNSUPPORTED_ARITHMETIC_OR_UNITS"
        verified_items.append(computed)

    for index, candidate in enumerate(unresolved_claims, start=1):
        if not isinstance(candidate, dict):
            unresolved_items.append({"id": f"ambiguous_{index}", "status": "unsupported_or_invalid", "reason": "Unresolved claim entry is not an object."})
            continue
        unresolved_id = str(candidate.get("id", f"ambiguous_{index}"))[:80]
        quote = str(candidate.get("source_quote", ""))
        reason = str(candidate.get("reason", "The mathematical relationship or required input is ambiguous."))[:600]
        quote_valid = bool(_normalise_source_fragment(quote)) and _normalise_source_fragment(quote) in _normalise_source_fragment(source_text)
        unresolved_items.append({
            "id": unresolved_id,
            "status": "ambiguous_not_calculated" if quote_valid else "unsupported_or_invalid",
            "source_quote": quote,
            "reason": reason if quote_valid else reason + " The quoted text is not an exact contiguous quotation from the original input.",
            "source_validation": "PASS_EXACT_QUOTE" if quote_valid else "FAIL_EXACT_QUOTE",
            "interpretation": False,
            "causality_assessed": False,
        })

    verified_count = sum(1 for item in verified_items if item.get("status") == "verified")
    invalid_count = len(verified_items) - verified_count + sum(1 for item in unresolved_items if item.get("status") == "unsupported_or_invalid")
    ambiguous_count = sum(1 for item in unresolved_items if item.get("status") == "ambiguous_not_calculated")
    mismatch_count = sum(1 for item in verified_items if item.get("expected_check", {}).get("status") == "MISMATCH")
    match_count = sum(1 for item in verified_items if item.get("expected_check", {}).get("status") == "MATCH")
    claimed_numeric_values: set[Decimal] = set()
    for candidate in claims:
        if not isinstance(candidate, dict):
            continue
        for operand in candidate.get("operands", []) if isinstance(candidate.get("operands"), list) else []:
            if isinstance(operand, dict) and "value" in operand:
                numeric = _normalise_numeric_token(str(operand.get("value")))
                if numeric is not None: claimed_numeric_values.add(numeric)
            if isinstance(operand, dict) and "uncertainty_abs" in operand:
                numeric = _normalise_numeric_token(str(operand.get("uncertainty_abs")))
                if numeric is not None: claimed_numeric_values.add(numeric)
        if candidate.get("expected_value") is not None:
            numeric = _normalise_numeric_token(str(candidate.get("expected_value")))
            if numeric is not None: claimed_numeric_values.add(numeric)
        if candidate.get("tolerance_abs") is not None:
            numeric = _normalise_numeric_token(str(candidate.get("tolerance_abs")))
            if numeric is not None: claimed_numeric_values.add(numeric)
    unassigned_numeric_literals = []
    for token in source_number_tokens:
        numeric = _normalise_numeric_token(token)
        if numeric is not None and numeric not in claimed_numeric_values:
            unassigned_numeric_literals.append(token)
    return {
        "schema_version": 1,
        "verifier_version": VERSION,
        "source_id": str(extraction.get("source_id", "")),
        "source_title": str(extraction.get("source_title", "")),
        "created_by": "LocalAI source-grounded calculation candidate validator",
        "extraction_mode": "LLM_PROPOSED_CANDIDATES_WITH_DETERMINISTIC_SOURCE_AND_ARITHMETIC_CHECKS",
        "candidate_count": len(claims),
        "ambiguous_count": ambiguous_count,
        "verified_count": verified_count,
        "invalid_count": invalid_count,
        "match_count": match_count,
        "mismatch_count": mismatch_count,
        "source_numeric_literal_count": len(source_number_tokens),
        "source_numeric_literals": source_number_tokens[:200],
        "unassigned_numeric_literals": unassigned_numeric_literals[:200],
        "calculations": verified_items,
        "unresolved_claims": unresolved_items,
        "scope": {
            "validates_exact_source_quotes": True,
            "validates_numeric_literals_and_units_in_operation_quote": True,
            "validates_expected_values_and_tolerances_in_source_quote": True,
            "does_arithmetic": True,
            "checks_unit_dimensions": True,
            "propagates_uncertainty": "worst_case_interval",
            "independently_validates_semantic_operation_choice": False,
            "interprets_causality": False,
            "selects_hypotheses": False,
            "warning": "Arithmetic results are conditional on the extractor-proposed relationship. The deterministic engine verifies quoted inputs, units and arithmetic, not whether the chosen operation is semantically appropriate or whether omitted numerical claims exist."
        }
    }


def render_extracted_report(result: dict[str, Any]) -> str:
    lines = [
        f"LocalAI Source-Grounded Calculation Extraction v{result['verifier_version']}",
        f"Source: {result.get('source_title') or result.get('source_id') or '(unspecified)' }",
        f"Candidates: {result['candidate_count']}; arithmetic verified: {result['verified_count']}; ambiguous/not calculated: {result.get('ambiguous_count', 0)}; unsupported/invalid: {result['invalid_count']}; matches: {result['match_count']}; mismatches: {result['mismatch_count']}",
        "",
    ]
    for item in result["calculations"]:
        lines.append(f"[{item.get('claim_status', item.get('status', 'UNKNOWN'))}] {item.get('id')}: {item.get('label', '')}")
        if item.get("status") == "verified":
            r = item["result"]
            lines.append(f"  Conditional result: {r['value']} {r['unit']} (interval {r['interval_low']}..{r['interval_high']} {r['unit']}; ±{r['uncertainty_abs']})")
            check = item.get("expected_check")
            if check:
                lines.append(f"  Reported-claim check: {check['status']} (reported {check['provided_value']} {check['provided_unit']}; delta {check['difference_from_calculated']} {r['unit']})")
        else:
            lines.append(f"  Not calculated: {item.get('error', 'unsupported candidate')}")
        lines.append(f"  Source quote: {item.get('source_quote', '')}")
        lines.append(f"  Operation quote: {item.get('operation_quote', '')}")
        lines.append("  Semantic relationship: model-proposed; not independently verified by the arithmetic engine.")
        lines.append("")
    for item in result.get("unresolved_claims", []):
        lines.append(f"[{item.get('status', 'UNKNOWN')}] {item.get('id')}: {item.get('reason', '')}")
        if item.get("source_quote"):
            lines.append(f"  Source quote: {item['source_quote']}")
    if result.get("unassigned_numeric_literals"):
        lines.append("Unassigned numeric literals (may include dates, times, IDs or quantities not requiring arithmetic): " + ", ".join(result["unassigned_numeric_literals"][:40]))
    lines += [
        "IMPORTANT LIMITATION:",
        "This process verifies exact source quotations, explicit numeric literals, units and deterministic arithmetic.",
        "It does not independently determine whether the extractor chose the correct mathematical relationship,",
        "whether all numerical claims were found, or what any result means causally. Unsupported candidates remain uncomputed.",
    ]
    return "\n".join(lines) + "\n"

def render_report(result: dict[str, Any]) -> str:
    lines = [f"LocalAI Calculation Verification v{result['verifier_version']}", f"Source: {result.get('source_title') or result.get('source_id') or '(unspecified)'}", f"Verified: {result['verified_count']}; invalid/unsupported: {result['invalid_count']}", ""]
    for item in result["calculations"]:
        lines.append(f"[{item['status'].upper()}] {item['id']}: {item['label']}")
        if item["status"] == "verified":
            r = item["result"]
            lines.append(f"  Result: {r['value']} {r['unit']} (interval {r['interval_low']} to {r['interval_high']} {r['unit']}; ±{r['uncertainty_abs']})")
            if item.get("expected_check"):
                ec = item["expected_check"]
                lines.append(f"  Expected-value check: {ec['status']} (difference {ec['difference_from_calculated']} {r['unit']})")
        else:
            lines.append(f"  Error: {item.get('error')}")
        lines.append(f"  Source: {item.get('source_quote','')}")
    lines += ["", "Scope: arithmetic and unit verification only. No causal interpretation or hypothesis selection."]
    return "\n".join(lines) + "\n"


def run_self_test() -> int:
    sample = {
        "schema_version": 1,
        "source_id": "self-test",
        "source_title": "Kestrel Shelf arithmetic checks",
        "calculations": [
            {"id": "pump_volume", "label": "132 minutes at 1.1 L/min", "operation": "multiply", "operands": [{"value":"132","unit":"min"},{"value":"1.1","unit":"L/min"}], "result_unit":"L", "expected_value":"145.2", "expected_unit":"L"},
            {"id": "tank_drop", "label": "Tank decline with ±25 L on each reading", "operation":"subtract", "operands":[{"value":"1800","unit":"L","uncertainty_abs":"25"},{"value":"1500","unit":"L","uncertainty_abs":"25"}], "result_unit":"L", "expected_value":"300", "expected_unit":"L"},
            {"id": "normal_half_day_use", "label":"Expected normal consumption over 12 hours", "operation":"multiply", "operands":[{"value":"300","unit":"L/day"},{"value":"0.5","unit":"day"}], "result_unit":"L", "expected_value":"150","expected_unit":"L"},
            {"id":"conductivity_change", "label":"220 to 233 µS/cm", "operation":"percent_change", "operands":[{"value":"220","unit":"uS/cm"},{"value":"233","unit":"uS/cm"}], "result_unit":"%"},
            {"id":"expected_stock_days", "label":"1500 L at 300 L/day", "operation":"divide", "operands":[{"value":"1500","unit":"L"},{"value":"300","unit":"L/day"}], "result_unit":"day", "expected_value":"5","expected_unit":"day"},
            {"id":"bad_claim", "label":"Reject a reported 27 L pump-volume result", "operation":"multiply", "operands":[{"value":"132","unit":"min"},{"value":"1.1","unit":"L/min"}], "result_unit":"L", "expected_value":"27","expected_unit":"L"}
        ]
    }
    output = verify_plan(sample)
    by_id = {x["id"]: x for x in output["calculations"]}
    assert by_id["pump_volume"]["result"]["value"] == "145.2"
    assert by_id["tank_drop"]["result"]["value"] == "300"
    assert by_id["tank_drop"]["result"]["uncertainty_abs"] == "50"
    assert by_id["normal_half_day_use"]["result"]["value"] == "150"
    assert by_id["conductivity_change"]["result"]["value"].startswith("5.909")
    assert by_id["expected_stock_days"]["result"]["value"] == "5"
    assert by_id["bad_claim"]["expected_check"]["status"] == "MISMATCH"
    assert by_id["bad_claim"]["expected_check"]["difference_from_calculated"] == "118.2"
    negative_tolerance = verify_one({"id":"negative_tolerance","operation":"multiply","operands":[{"value":"132","unit":"min"},{"value":"1.1","unit":"L/min"}],"result_unit":"L","expected_value":"27","expected_unit":"L","tolerance_abs":"-1"})
    assert negative_tolerance["status"] == "unsupported_or_invalid"
    assert "tolerance_abs cannot be negative" in negative_tolerance["error"]

    # Source-grounded extraction checks: exact quote + numeric/unit literals are
    # required before the proposed relationship is calculated.
    extraction_source = "The pump ran for 132 minutes at 1.1 L/min and delivered 27 L."
    extraction = {
        "schema_version": 1,
        "source_id": "extraction-self-test",
        "claims": [{
            "id": "pump_claim",
            "label": "Check the reported pump output",
            "source_quote": extraction_source,
            "operation_quote": "132 minutes at 1.1 L/min",
            "operation": "multiply",
            "operands": [{"value": "132", "unit": "min"}, {"value": "1.1", "unit": "L/min"}],
            "result_unit": "L",
            "expected_value": "27",
            "expected_unit": "L",
        }, {
            "id": "invented_operand",
            "label": "Candidate containing an invented number",
            "source_quote": extraction_source,
            "operation_quote": "132 minutes at 1.1 L/min",
            "operation": "multiply",
            "operands": [{"value": "999", "unit": "min"}, {"value": "1.1", "unit": "L/min"}],
            "result_unit": "L",
        }, {
            "id": "invented_tolerance",
            "label": "Candidate containing an invented tolerance",
            "source_quote": extraction_source,
            "operation_quote": "132 minutes at 1.1 L/min",
            "operation": "multiply",
            "operands": [{"value": "132", "unit": "min"}, {"value": "1.1", "unit": "L/min"}],
            "result_unit": "L",
            "expected_value": "27",
            "expected_unit": "L",
            "tolerance_abs": "100",
        }],
        "unresolved_claims": [{"id": "unresolved_example", "source_quote": extraction_source, "reason": "No validated calibration factor is supplied."}]
    }
    extracted_result = verify_extracted_claims(extraction_source, extraction)
    extracted_by_id = {x["id"]: x for x in extracted_result["calculations"]}
    assert extracted_by_id["pump_claim"]["status"] == "verified"
    assert extracted_by_id["pump_claim"]["expected_check"]["status"] == "MISMATCH"
    assert extracted_by_id["pump_claim"]["semantic_relation_status"] == "MODEL_PROPOSED_NOT_INDEPENDENTLY_VERIFIED"
    assert extracted_by_id["invented_operand"]["status"] == "unsupported_or_invalid"
    assert "not present" in extracted_by_id["invented_operand"]["error"]
    assert extracted_by_id["invented_tolerance"]["status"] == "unsupported_or_invalid"
    assert "tolerance_abs" in extracted_by_id["invented_tolerance"]["error"]
    assert extracted_result["unresolved_claims"][0]["status"] == "ambiguous_not_calculated"

    bad_quote = dict(extraction)
    bad_quote["claims"] = [dict(extraction["claims"][0], source_quote="The pump ran for 132 hours at 1.1 L/min and delivered 27 L.")]
    bad_quote_result = verify_extracted_claims(extraction_source, bad_quote)
    assert bad_quote_result["calculations"][0]["status"] == "unsupported_or_invalid"
    print("Calculation verifier v1.1 self-test passed: static arithmetic, exact source/operation quotes, numeric/unit/uncertainty/tolerance grounding, mismatch detection and rejection of invented operands and tolerances.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="LocalAI deterministic calculation verifier and source-grounded claim checker")
    parser.add_argument("command", choices=["self-test", "verify", "verify-extracted"])
    parser.add_argument("--input", default="", help="Static calculation plan JSON for verify")
    parser.add_argument("--source-file", default="", help="Original UTF-8 input text for verify-extracted")
    parser.add_argument("--candidate-input", default="", help="Model-proposed extraction JSON for verify-extracted")
    parser.add_argument("--output", default="")
    args = parser.parse_args()
    # Use the shared low-priority compute profile; this verifier is light, but
    # keeping its execution contract consistent costs essentially nothing.
    try:
        compute_dir = Path(__file__).resolve().parent / "Compute"
        if str(compute_dir) not in sys.path:
            sys.path.insert(0, str(compute_dir))
        from ResourcePolicy import apply_python_task
        apply_python_task("CalculationVerifier", logger=lambda message: print(message, flush=True))
    except Exception as exc:
        print(f"Resource policy notice: {exc}", file=sys.stderr)
    if args.command == "self-test":
        return run_self_test()
    if args.command == "verify":
        if not args.input:
            parser.error("verify requires --input")
        input_path = Path(args.input).expanduser().resolve()
        with input_path.open("r", encoding="utf-8-sig") as handle:
            plan = json.load(handle)
        result = verify_plan(plan)
        render = render_report
        exit_code = 0 if result["invalid_count"] == 0 else 2
    else:
        if not args.source_file or not args.candidate_input:
            parser.error("verify-extracted requires --source-file and --candidate-input")
        source_path = Path(args.source_file).expanduser().resolve()
        candidate_path = Path(args.candidate_input).expanduser().resolve()
        source_text = source_path.read_text(encoding="utf-8-sig")
        extraction = _parse_extraction_json(candidate_path.read_text(encoding="utf-8-sig"))
        result = verify_extracted_claims(source_text, extraction)
        render = render_extracted_report
        # Unsupported candidates are safely retained and marked; they do not make
        # the pipeline fail. Malformed extraction JSON or I/O errors still fail.
        exit_code = 0
    if args.output:
        out_path = Path(args.output).expanduser().resolve()
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        report_path = out_path.with_suffix(".txt")
        report_path.write_text(render(result), encoding="utf-8")
        print(f"Structured results: {out_path}")
        print(f"Readable report: {report_path}")
    else:
        print(render(result))
    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
