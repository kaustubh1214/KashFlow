import { defineAuth } from '@aws-amplify/backend';

/** Email sign-in. SMS sign-in is left out because AWS charges per message. */
export const auth = defineAuth({
  loginWith: { email: true },
});
