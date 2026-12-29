import { a, defineData, type ClientSchema } from '@aws-amplify/backend';

/**
 * Backup of parsed payments. Each user can read and change only their own.
 * The original SMS or notification text is never sent, so there is no field
 * for it here.
 */
const schema = a.schema({
  Payment: a
    .model({
      amountPaise: a.integer().required(),
      isDebit: a.boolean().required(),
      at: a.datetime().required(),
      payee: a.string(),
      accountLast4: a.string(),
      bank: a.string(),
      channel: a.string(),
      category: a.string().required(),
      transfer: a.boolean().required(),
      deleted: a.boolean(),
    })
    .authorization((allow) => [allow.owner()]),
});

export type Schema = ClientSchema<typeof schema>;

export const data = defineData({
  schema,
  authorizationModes: { defaultAuthorizationMode: 'userPool' },
});
