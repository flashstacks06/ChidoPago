import os
import tempfile
import unittest
from datetime import datetime, timezone

from overlay import IDLE_TEXT, Overlay, format_line, money, write_atomic

NOW = 1_800_000_000.0


def iso(t):
    return datetime.fromtimestamp(t, timezone.utc).isoformat()


class FormatTests(unittest.TestCase):
    def test_money(self):
        self.assertEqual(money(1), "$1")
        self.assertEqual(money(15.5), "$15.50")

    def test_entregada_con_latencia(self):
        ev = {"type": "entregada", "folio": 1302, "pesos": 1, "deliverMs": 1800}
        self.assertEqual(format_line(ev), "✓ $1 recibido · Folio #1302 · crédito en 1.8 s")

    def test_entregada_sin_latencia(self):
        ev = {"type": "entregada", "folio": 7, "pesos": 15}
        self.assertEqual(format_line(ev), "✓ $15 recibido · Folio #7 · crédito entregado")

    def test_acreditada(self):
        ev = {"type": "acreditada", "folio": 7, "pesos": 15}
        self.assertTrue(format_line(ev).endswith("enviando crédito…"))

    def test_eventos_invalidos(self):
        for ev in [{}, None, {"type": "x", "folio": 1, "pesos": 1}, {"type": "entregada", "folio": "a", "pesos": 1}]:
            self.assertIsNone(format_line(ev))


class OverlayTests(unittest.TestCase):
    def test_inicia_con_mensaje_normal(self):
        self.assertEqual(Overlay().text(NOW), IDLE_TEXT)

    def test_muestra_y_expira(self):
        o = Overlay(hold_s=90)
        o.on_event({"type": "entregada", "folio": 5, "pesos": 1, "deliverMs": 2000, "at": iso(NOW)}, NOW)
        self.assertIn("Folio #5", o.text(NOW + 10))
        self.assertEqual(o.text(NOW + 91), IDLE_TEXT)

    def test_entregada_reemplaza_a_acreditada_del_mismo_folio(self):
        o = Overlay()
        o.on_event({"type": "acreditada", "folio": 5, "pesos": 1, "at": iso(NOW)}, NOW)
        self.assertIn("enviando", o.text(NOW + 1))
        o.on_event({"type": "entregada", "folio": 5, "pesos": 1, "deliverMs": 1500, "at": iso(NOW + 2)}, NOW + 2)
        self.assertIn("1.5 s", o.text(NOW + 3))

    def test_no_retrocede_a_folio_anterior(self):
        o = Overlay()
        o.on_event({"type": "entregada", "folio": 9, "pesos": 1, "at": iso(NOW)}, NOW)
        o.on_event({"type": "entregada", "folio": 8, "pesos": 1, "at": iso(NOW)}, NOW)
        self.assertIn("Folio #9", o.text(NOW))

    def test_evento_viejo_retained_se_ignora(self):
        o = Overlay(hold_s=90)
        o.on_event({"type": "entregada", "folio": 3, "pesos": 1, "at": iso(NOW - 3600)}, NOW)
        self.assertEqual(o.text(NOW), IDLE_TEXT)


class WriteTests(unittest.TestCase):
    def test_escritura_atomica_con_acentos(self):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "sub", "overlay.txt")
            write_atomic(p, "✓ crédito")
            with open(p, encoding="utf-8") as f:
                self.assertEqual(f.read(), "✓ crédito")
            self.assertFalse(os.path.exists(p + ".tmp"))


if __name__ == "__main__":
    unittest.main()
