import { Inject, Injectable } from "@nestjs/common";
import { BillingService, Ledger, regionToken, type Region } from "./billing.js";

@Injectable()
export class InvoiceService {
  constructor(
    readonly billing: BillingService,
    readonly ledger: Ledger,
    @Inject(regionToken) readonly region: Region,
  ) {}
}
