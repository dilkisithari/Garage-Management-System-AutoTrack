// Quotation Builder: Dynamic rows & live calculation of Subtotals, Discount, VAT, and Grand Total
(function () {
    var form = document.getElementById('quotation-form');
    if (!form) return;

    function money(n) {
        return 'LKR ' + n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    }

    function num(val) {
        var n = parseFloat(val);
        return isNaN(n) ? 0 : n;
    }

    const customer = document.getElementById('CustomerId');
    const vehicle = document.getElementById('VehicleId');
    const message = document.getElementById('vehicle-message');
    let lookup;

    customer.addEventListener('change', async function () {
        lookup?.abort();
        vehicle.replaceChildren(new Option('Select a vehicle', ''));
        message.textContent = '';
        if (!customer.value) return;

        lookup = new AbortController();
        message.textContent = 'Loading vehicles…';
        try {
            const url = customer.dataset.customersUrl + '/' + encodeURIComponent(customer.value) + '/vehicles';
            const response = await fetch(url, { signal: lookup.signal });
            if (!response.ok) throw new Error('Vehicle lookup failed');
            const vehicles = await response.json();
            for (const item of vehicles) {
                vehicle.add(new Option([item.vehicleNo, item.model].filter(Boolean).join(' '), item.id));
            }
            message.textContent = vehicles.length ? '' : 'This customer has no registered vehicles.';
        } catch (error) {
            if (error.name !== 'AbortError') message.textContent = 'Could not load vehicles. Select the customer again.';
        }
    });

    function reindex() {
        form.querySelectorAll('tr.quote-row').forEach(function (row, index) {
            row.querySelectorAll('[name]').forEach(function (input) {
                input.name = input.name.replace(/^Items\[\d+\]/, 'Items[' + index + ']');
                input.id = 'Items_' + index + '__' + input.name.split('.')[1];
            });
        });
    }

    function roundMoney(value) {
        return Math.round((value + Number.EPSILON) * 100) / 100;
    }

    function subtotal(section) {
        let total = 0;
        form.querySelectorAll('[data-rows="' + section + '"] tr.quote-row').forEach(function (row) {
            const quantity = num(row.querySelector('.js-quantity').value);
            const price = num(row.querySelector('.js-price').value);
            const line = roundMoney(quantity * price);
            row.querySelector('.js-line-total').textContent = money(line).slice(4);
            total += line;
        });
        return roundMoney(total);
    }

    function recalc() {
        const partsTotal = subtotal('parts');
        const labourTotal = subtotal('labour');
        var netSubtotal = partsTotal + labourTotal;
        var discountPct = num(document.getElementById('input-discount').value);
        if (discountPct < 0) discountPct = 0;
        if (discountPct > 100) discountPct = 100;

        var discountAmt = roundMoney(netSubtotal * discountPct / 100);
        var afterDiscount = netSubtotal - discountAmt;
        var vatChecked = document.getElementById('input-vat').checked;
        var vatAmt = vatChecked ? roundMoney(afterDiscount * 0.18) : 0;
        var grandTotal = afterDiscount + vatAmt;

        document.getElementById('display-parts-subtotal').textContent = money(partsTotal);
        document.getElementById('display-labour-subtotal').textContent = money(labourTotal);
        document.getElementById('display-net-subtotal').textContent = money(netSubtotal);
        document.getElementById('display-discount-amount').textContent = '- ' + money(discountAmt);
        document.getElementById('display-vat-amount').textContent = money(vatAmt);
        document.getElementById('display-grand-total').textContent = money(grandTotal);
    }

    function addRow(section) {
        var tbody = form.querySelector('[data-rows="' + section + '"]');
        var template = document.getElementById('tpl-' + section);
        tbody.append(template.content.cloneNode(true));
        reindex();
        recalc();
    }

    // Event Delegation
    form.addEventListener('input', function (e) {
        if (e.target.matches('.js-quantity, .js-price, #input-discount')) recalc();
    });

    form.addEventListener('change', function (e) {
        if (e.target.id === 'input-vat') recalc();
    });

    form.addEventListener('click', function (e) {
        var btnAdd = e.target.closest('[data-add-row]');
        if (btnAdd) {
            e.preventDefault();
            addRow(btnAdd.dataset.addRow);
            return;
        }

        var btnDel = e.target.closest('[data-remove-row]');
        if (btnDel) {
            e.preventDefault();
            var tr = btnDel.closest('tr');
            tr.remove();
            reindex();
            recalc();
        }
    });

    recalc();
})();
