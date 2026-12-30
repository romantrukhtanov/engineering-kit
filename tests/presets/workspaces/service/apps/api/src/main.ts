import "reflect-metadata";
import { Module } from "@nestjs/common";
import { NestFactory } from "@nestjs/core";
import { BillingService, Ledger, regionToken } from "./billing.js";
import { InvoiceService } from "./invoice.js";

@Module({
  providers: [
    BillingService,
    {
      provide: Ledger,
      useValue: { balance: 42 },
    },
    {
      provide: regionToken,
      useValue: { country: "US" },
    },
    InvoiceService,
  ],
})
class BillingModule {}

const application = await NestFactory.createApplicationContext(BillingModule, {
  logger: false,
  abortOnError: false,
});
export const invoice = application.get(InvoiceService);
await application.close();
