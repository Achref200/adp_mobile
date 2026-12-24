import { db } from '../config/database.js';
import { insertStarterProjects } from '../config/seed.js';
// npm run manage -- admin <e-mail> | starter-content | list-demo-accounts
const [command, argument] = process.argv.slice(2);
if (command === 'admin' && argument) {
    const { rowCount } = await db.query("UPDATE users SET role = 'admin' WHERE email = $1 AND deleted_at IS NULL RETURNING id", [argument.toLowerCase()]);
    console.log(rowCount ? 'This account is now an administrator.' : 'No account uses this e-mail. Create it in the app first.');
}
else if (command === 'starter-content') {
    console.log(`${await insertStarterProjects(db, 'draft')} project(s) added as drafts.`);
}
else if (command === 'list-demo-accounts') {
    // Older versions created these accounts, with a password published in the repository.
    const { rows } = await db.query("SELECT id, email, role FROM users WHERE id::text LIKE '00000000-0000-4000-8000-%' AND deleted_at IS NULL");
    console.log(rows.length ? rows : 'No demo account left.');
}
else
    console.log('Usage: npm run manage -- admin <e-mail> | starter-content | list-demo-accounts');
await db.close();
