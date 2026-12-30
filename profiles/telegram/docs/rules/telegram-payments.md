# Telegram bot: payments

A payment in a bot is two updates. A question before the charge, the pre-checkout query, must be answered within ten seconds of Telegram sending it. A message after the charge, the successful payment, is the only proof of payment. Each can arrive twice. The pay button of an invoice can be pressed more than once, so two attempts to pay one order can be under way at the same moment, and an approved attempt may never be paid. The service rules on payments apply; these are the steps that are specific to Telegram.

## In short

- MUST answer the question before the charge fast, and reserve the order
- MUST fulfil on the payment message, once per order
- MUST handle refunds, renewals and support
- MUST reconcile payments after updates were lost

## MUST answer the question before the charge fast, and reserve the order

The ten seconds include the time the update spent on its way and in a queue. An answer that arrives late cancels the payment; an approval given twice lets one order be charged twice.

Bad: the question put in the same queue as everything else; access granted when it is answered; two attempts on one order both approved; an order locked for ever by an attempt that was approved and abandoned; the amount taken from the update without comparing it with the order
Good:

1. The order exists before the invoice is sent, and the invoice payload is its identifier.
2. The question takes a fast path of its own, ahead of ordinary updates and outside the limits on senders.
3. Answering it checks the payer, the order, the currency and the total: the order, plus the shipping option chosen, plus a tip within what the invoice allows.
4. In the same atomic step the order is reserved for this attempt. The reservation is keyed by the identifier of the question, so a repeat of the same question gets the same answer.
5. The reservation expires, so an abandoned attempt frees the order. While it is live, another attempt on a one-time order is refused.
6. A shipping question comes only for an invoice with flexible shipping. It carries no amount: check the address, the order and the payer.

Broken when: the question can wait behind ordinary work, or it is approved without checking the payer, the total and the currency against the order, or a repeat of the same question can get a different answer, or two attempts to pay a one-time order can both be approved while the first reservation is live, or an abandoned attempt keeps the order reserved without an expiry.
Check context: pull request

## MUST fulfil on the payment message, once per order

The payment message does not say which attempt it belongs to, so it cannot be matched to a reservation. It is matched to a payment and to an order.

Bad: the goods delivered again when the payment message is redelivered; two payments for one invoice both fulfilled; a repeat of an already fulfilled payment refunded, so that the person keeps both the goods and the money
Good:

1. Look up Telegram's payment identifier first. A payment the service already knows changes nothing.
2. A new payment is compared with the order: the currency and the total actually paid. A payment that does not match is refunded.
3. It is recorded in one transaction with what it causes, in a record that is unique by Telegram's payment identifier and also keeps the provider's.
4. What it causes is decided by the order alone: an order that is unpaid and can still be delivered is fulfilled; any other is refunded.
5. So a one-time order is fulfilled once, and a different, further payment for it is refunded.

Broken when: anything is granted before the successful payment message, or the paid total and currency are not compared with the order, or a redelivered payment message fulfils or refunds anything, or a one-time order can be fulfilled by two payments instead of the second being refunded, or fulfilment and the payment record are not written in one transaction.
Check context: pull request

## MUST handle refunds, renewals and support

Bad: a refund sent twice because the first call timed out; a renewal of a subscription refunded as a duplicate; access left in place after a refund; digital goods sold in a currency the platform does not allow for them
Good: a refund is safe to repeat and takes back what was granted: Stars are refunded through the Bot API, other currencies through the provider; for a subscription the first payment fulfils the order and each later one extends it; the bot answers `/paysupport`, which the platform requires for payments in Stars, and shows its terms; digital goods and services sold inside Telegram are priced in Stars

Broken when: a repeated refund call can refund twice, or a refund leaves what was granted in place, or a renewal is treated as a duplicate or does not extend what the first payment granted, or the bot takes payments in Stars and does not answer the support command or show its terms, or digital goods are sold inside Telegram in another currency.
Check context: pull request

## MUST reconcile payments after updates were lost

Telegram drops undelivered updates after a day. A payment update lost that way is money taken and nothing delivered.

Bad: payments known only from the updates that happened to arrive
Good: after an outage the service compares its records with the source: Stars against `getStarTransactions`, read to its last page, telling incoming payments from refunds; other currencies against the provider's own record; a payment found this way counts as the payment message and goes through the same fulfilment steps

Broken when: a payment that Telegram or the provider recorded can stay unknown to the service after an outage, or a payment found by reconciliation is not fulfilled through the same steps as a payment message.
Check context: pull request
