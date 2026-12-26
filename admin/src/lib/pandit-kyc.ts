import DatabaseService from '@/lib/database';

// Aadhaar numbers live in their own collection, never on the users document: many APIs return user records
// (app, website, lists), and none of them may carry one. Staff only ever see the last four digits.
const col = () => DatabaseService.getCollection('user_kyc');

export const saveAadhaar = async (user_id: string, aadhaar: string) => {
  await (await col()).updateOne({ user_id }, { $set: { aadhaar_number: aadhaar, updated_at: new Date() } }, { upsert: true });
};
export const maskedAadhaar = async (user_id: string): Promise<string> => {
  const n = String((await (await col()).findOne({ user_id }))?.aadhaar_number ?? '');
  return n ? `XXXX XXXX ${n.slice(-4)}` : '';
};
export const deleteKyc = async (user_id: unknown) => { if (user_id) await (await col()).deleteMany({ user_id: String(user_id) }); };
