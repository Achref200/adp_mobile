import nodemailer from 'nodemailer';
import { env, features } from '../config/env.js';
const transport = features.email
    ? nodemailer.createTransport({
        host: env.SMTP_HOST, port: env.SMTP_PORT, secure: env.SMTP_PORT === 465,
        auth: env.SMTP_USER ? { user: env.SMTP_USER, pass: env.SMTP_PASS } : undefined,
        connectionTimeout: 8000, greetingTimeout: 8000, socketTimeout: 10000,
    })
    : null;
/** Never throws: a mail problem must not undo what the person just did. */
export async function sendMail(to, subject, text) {
    if (!transport)
        return false;
    try {
        await transport.sendMail({ from: env.SMTP_FROM, to, subject, text: `${text}\n\nAssociation Djerba Project` });
        return true;
    }
    catch (error) {
        console.error('[Mail] Sending failed.', error instanceof Error ? error.message : error);
        return false;
    }
}
