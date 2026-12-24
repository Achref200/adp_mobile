import { env, features } from '../config/env.js';
import { AppError } from '../types/api.js';

export type HelloAssoPayment = { id: number; amount: number; state: string };
export type CheckoutIntent = { id: number; metadata?: Record<string, string>; order?: { id: number; payments?: HelloAssoPayment[] } };
export type CheckoutInput = {
  amountCents: number; itemName: string; containsDonation: boolean; returnUrl: (result: 'success' | 'cancelled' | 'error') => string;
  payer: { firstName?: string; lastName?: string; email?: string }; metadata: Record<string, string>;
};

/** HelloAsso rejects the whole payment for names it finds suspicious, so doubtful ones are left out: the payer types them on the form. */
export function payerFor(input: CheckoutInput['payer']): Record<string, string> | undefined {
  const clean = (value?: string) => value?.trim().replace(/\s+/g, ' ') ?? '';
  const ok = (name: string) =>
    name.length > 1 && /^[A-Za-zÀ-ÖØ-öø-ÿ' -]+$/.test(name) && /[aeiouyà-öø-ÿ]/i.test(name) && !/(.)\1\1/i.test(name) &&
    !['firstname', 'lastname', 'unknown', 'user', 'admin', 'name', 'nom', 'prénom', 'prenom', 'test', 'anonyme'].includes(name.toLowerCase());
  const first = clean(input.firstName);
  const last = clean(input.lastName);
  const payer: Record<string, string> = {};
  if (ok(first) && ok(last) && first.toLowerCase() !== last.toLowerCase()) Object.assign(payer, { firstName: first, lastName: last });
  if (input.email) payer.email = input.email;
  return Object.keys(payer).length ? payer : undefined;
}

export class HelloAssoClient {
  private readonly base = env.HELLOASSO_ENVIRONMENT === 'production' ? 'https://api.helloasso.com' : 'https://api.helloasso-sandbox.com';
  private token?: { value: string; expiresAt: number };

  async createCheckout(input: CheckoutInput): Promise<{ id: string; redirectUrl: string }> {
    const body = {
      totalAmount: input.amountCents, initialAmount: input.amountCents, itemName: input.itemName.slice(0, 250), containsDonation: input.containsDonation,
      backUrl: input.returnUrl('cancelled'), errorUrl: input.returnUrl('error'), returnUrl: input.returnUrl('success'), metadata: input.metadata,
    };
    const payer = payerFor(input.payer);
    let response = await this.call('/checkout-intents', { method: 'POST', body: JSON.stringify({ ...body, payer }) });
    if (response.status === 400 && payer) response = await this.call('/checkout-intents', { method: 'POST', body: JSON.stringify(body) });
    if (!response.ok) {
      console.error('[HelloAsso] Checkout refused.', response.status, (await response.text()).slice(0, 500));
      if (response.status === 409) throw new AppError(503, 'payments_unavailable', "HelloAsso n'autorise pas encore l'association à encaisser. L'équipe ADP doit terminer la vérification du compte.");
      throw new AppError(502, 'payment_provider_error', "HelloAsso n'a pas pu ouvrir le paiement. Rien n'a été débité, réessayez dans un instant.");
    }
    const data = (await response.json()) as { id: number; redirectUrl: string };
    return { id: String(data.id), redirectUrl: data.redirectUrl };
  }

  async getCheckout(id: string): Promise<CheckoutIntent> {
    const response = await this.call(`/checkout-intents/${encodeURIComponent(id)}`);
    if (!response.ok) throw new AppError(502, 'payment_provider_error', 'HelloAsso ne répond pas pour le moment. Votre paiement sera vérifié automatiquement.');
    return (await response.json()) as CheckoutIntent;
  }

  private async call(path: string, init: RequestInit = {}): Promise<Response> {
    if (!features.payments) throw new AppError(503, 'payments_unavailable', "Le paiement en ligne n'est pas encore activé.");
    try {
      return await fetch(`${this.base}/v5/organizations/${encodeURIComponent(env.HELLOASSO_ORGANIZATION_SLUG!)}${path}`, {
        ...init, signal: AbortSignal.timeout(12_000),
        headers: { authorization: `Bearer ${await this.accessToken()}`, 'content-type': 'application/json', accept: 'application/json' },
      });
    } catch (error) {
      if (error instanceof AppError) throw error;
      throw new AppError(502, 'payment_provider_error', 'HelloAsso est injoignable pour le moment. Réessayez dans un instant.');
    }
  }

  private async accessToken(): Promise<string> {
    if (this.token && this.token.expiresAt > Date.now() + 60_000) return this.token.value;
    const response = await fetch(`${this.base}/oauth2/token`, {
      method: 'POST', signal: AbortSignal.timeout(8000),
      body: new URLSearchParams({ grant_type: 'client_credentials', client_id: env.HELLOASSO_CLIENT_ID!, client_secret: env.HELLOASSO_CLIENT_SECRET! }),
    });
    if (!response.ok) {
      console.error('[HelloAsso] Authentication refused.', response.status);
      throw new AppError(502, 'payment_provider_error', "HelloAsso a refusé la connexion de l'association. L'équipe ADP doit vérifier ses clés.");
    }
    const token = (await response.json()) as { access_token: string; expires_in: number | string };
    this.token = { value: token.access_token, expiresAt: Date.now() + Number(token.expires_in) * 1000 };
    return this.token.value;
  }
}
