(function () {
    const form = document.querySelector('form[data-prices-url]');
    if (!form) return;

    function money(n) {
        return 'LKR ' + n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    }

    async function lookupPrice(button) {
        const row = button.closest('tr');
        const description = row.querySelector('.js-description');
        const price = row.querySelector('.js-price');
        const status = row.querySelector('[role="status"]');
        const isPart = button.dataset.lookupPrice === 'part';
        const search = isPart ? description.value.trim() : '';
        const originalPrice = price.value;
        const url = new URL(form.dataset.pricesUrl, location.href);
        if (search) url.searchParams.set('search', search);

        button.disabled = true;
        status.textContent = 'Loading…';
        try {
            const response = await fetch(url);
            if (!response.ok) throw new Error('Price lookup failed');
            const parts = await response.json();
            if (price.value !== originalPrice || (isPart && description.value.trim() !== search)) {
                status.textContent = '';
                return;
            }

            const matches = parts.filter(part => (isPart ? part.unitPrice : part.labourRate) != null);
            if (!matches.length) {
                status.textContent = isPart ? 'No matching price. Enter it manually.' : 'No hourly rates set. Enter one manually.';
                return;
            }

            function apply(part) {
                if (isPart) description.value = part.name;
                price.value = isPart ? part.unitPrice : part.labourRate;
                price.dispatchEvent(new Event('input', { bubbles: true }));
            }

            if (isPart && matches.length === 1) {
                apply(matches[0]);
                return;
            }

            const select = document.createElement('select');
            select.className = 'form-select form-select-sm';
            select.setAttribute('aria-label', isPart ? 'Select a part' : 'Select a part for the hourly rate');
            select.add(new Option('Select a part', ''));
            for (const part of matches) {
                const amount = isPart ? part.unitPrice : part.labourRate;
                select.add(new Option(part.code + ' – ' + part.name + ' – ' + money(amount), part.id));
            }
            select.addEventListener('change', function () {
                if (select.value) apply(matches.find(part => part.id === Number(select.value)));
            });
            status.replaceChildren(select);
        } catch {
            status.textContent = 'Could not load prices. Enter the amount manually.';
        } finally {
            button.disabled = false;
        }
    }

    form.addEventListener('input', function (e) {
        if (e.target.matches('.js-description, .js-price')) {
            e.target.closest('tr').querySelector('[role="status"]').textContent = '';
        }
    });

    form.addEventListener('click', function (e) {
        const button = e.target.closest('[data-lookup-price]');
        if (button) lookupPrice(button);
    });
})();
