"""Manual price persistence and a usable financial document sheet; never authorize synthetic data."""
from activity import restart
from device import wait, tap, type_text, hide_keyboard, reveal, evidence


def finance_cases():
    restart()
    tap('Finanzas')
    tap('Precios de Mercado')
    tap('0')
    type_text('123.45')
    wait('123.45')
    hide_keyboard()
    reveal('GUARDAR PRECIOS')
    tap('GUARDAR PRECIOS')
    restart()
    tap('Finanzas')
    wait('Novillo: $123.45/kg', contains=True)
    evidence('persisted-manual-price')
    tap('+')
    wait('Registrar comprobante')
    tap('0')
    type_text('12.50')
    tap('Cliente / proveedor')
    type_text('Synthetic supplier')
    wait('Synthetic supplier')
    hide_keyboard()
    reveal('GUARDAR')
    _, submit = wait('GUARDAR', control=True)
    assert submit.get('enabled') == 'false', 'A document requires an authorized device'
    evidence('financial-sheet-offline')
    return ['manual price keeps keyboard focus and persists with its source after restart',
            'financial sheet accepts cents and a counterparty but refuses an unauthorized capture']
