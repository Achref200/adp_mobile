// Set before anything reads the configuration: tests never touch a real database or service.
Object.assign(process.env, {
  NODE_ENV: 'test', DATABASE_URL: '', LOCAL_DATABASE_DIR: 'memory://', SEED_EXAMPLES: 'false',
  JWT_ACCESS_SECRET: 'a'.repeat(40), EPASS_SIGNING_SECRET: 'b'.repeat(40), APP_ORIGIN: 'https://adp.test', PUBLIC_API_URL: 'https://api.adp.test',
  HELLOASSO_ENVIRONMENT: 'production', HELLOASSO_CLIENT_ID: 'id', HELLOASSO_CLIENT_SECRET: 'secret', HELLOASSO_ORGANIZATION_SLUG: 'adp', HELLOASSO_WEBHOOK_SECRET: '', HELLOASSO_DONATION_FORM_URL: '',
  GOOGLE_CLIENT_IDS: 'web-id,ios-id', GOOGLE_CLIENT_ID: '', APPLE_CLIENT_IDS: 'app.bundle', APPLE_TEAM_ID: '', APPLE_KEY_ID: '', APPLE_PRIVATE_KEY: '', ADMIN_EMAILS: 'president@adp.test', FIRST_ADMIN_CODE: '',
  SMTP_HOST: '', SMTP_FROM: '', FIREBASE_SERVICE_ACCOUNT: '', CONTACT_EMAIL: '',
});
