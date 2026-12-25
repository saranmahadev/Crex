// A reset link that lands on the home page is passed to the reset page.
if (/(^#|&)(access_token|error)=/.test(location.hash)) {
  location.replace('reset/' + location.hash);
}
