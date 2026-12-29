          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _invoiceBusy ? null : () => _invoice(share: false),
                  icon: _invoiceBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('فاتورة PDF'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _invoiceBusy ? null : () => _invoice(share: true),
                icon: const Icon(Icons.share_outlined),
                label: const Text('مشاركة'),
              ),
            ],
          ),
