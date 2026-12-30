import { Injectable } from "@nestjs/common";

@Injectable()
export class BillingService {
  readonly currency = "USD";
}

export abstract class Ledger {
  abstract readonly balance: number;
}

export const regionToken = Symbol("region");
export type Region = { country: string };
