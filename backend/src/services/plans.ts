/** Yearly dues. The price is always taken from here, never from the phone. */
export const plans = [
  { id: 'individual', name: 'Individuelle', description: 'Une personne', amountCents: 3000 },
  { id: 'family', name: 'Familiale', description: 'Le foyer, sous un même toit', amountCents: 5000 },
  { id: 'diaspora', name: 'Diaspora', description: 'Vous vivez hors de Djerba', amountCents: 4000 },
  { id: 'benefactor', name: 'Bienfaiteur', description: 'Vous soutenez davantage les actions', amountCents: 10000 },
] as const;
export const planName = (id: string): string => plans.find((plan) => plan.id === id)?.name ?? id;
