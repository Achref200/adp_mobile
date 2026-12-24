export type MembershipStatus = 'draft' | 'submitted' | 'paymentConfirmed' | 'pendingReview' | 'active' | 'rejected' | 'expired';
export type Role = 'member' | 'editor' | 'admin';
export type ApiUser = {
  id: string; firstName: string; lastName: string; email: string; country: string;
  directoryVisible: boolean; role: Role; interests: string[]; referralCode: string | null; createdAt: string | Date;
};
export class AppError extends Error {
  constructor(public readonly statusCode: number, public readonly code: string, message: string, public readonly details?: unknown) { super(message); }
}
