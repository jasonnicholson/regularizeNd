function dctProbe(sVal)
addpath(fullfile(fileparts(mfilename('fullpath')), '..', '..', 'source'));
rng(2);
nGrid = [40 50 60];
g = {linspace(0,1,nGrid(1)), linspace(0,2,nGrid(2)), linspace(0,3,nGrid(3))};
s = sVal*[1 1 1];
f = @(X) sin(3*X(:,1)).*cos(2*X(:,2)) + X(:,3).^2/5;
[X1,X2,X3] = ndgrid(g{:});
keep = rand(nGrid) > 0.5; keep(10:25, 10:30, 20:45) = false;
cases = {'nodes 50% missing + hole', [X1(keep) X2(keep) X3(keep)]; ...
         'scattered 6k linear', [rand(6e3,1)*1, rand(6e3,1)*2, rand(6e3,1)*3]; ...
         'full grid (class 1)', [X1(:) X2(:) X3(:)]};
for i = 1:size(cases,1)
  x = cases{i,2}; y = f(x) + 0.05*randn(size(x,1),1); m = size(x,1);
  [A, L] = regularizeNdMatrices(x, g, s);
  K = A'*A; for k=1:3, K = K + L{k}'*L{k}; end
  b = A'*y; zRef = K\b;
  alpha = full(sum(sum(A'*A)))/prod(nGrid);
  lam = alpha;
  for k = 1:3
    n = nGrid(k); h = g{k}(2)-g{k}(1); nEq = prod(nGrid)/n*(n-2);
    ck = s(k)*sqrt(m/nEq)*(g{k}(end)-g{k}(1))^2;
    ev = (2-2*cos(pi*(0:n-1)'/n)).^2/h^4; sz = ones(1,3); sz(k) = n;
    lam = lam + ck^2*reshape(ev, sz);
  end
  Minv = @(r) reshape(idctn3(dctn3(reshape(r,nGrid))./lam),[],1);
  tic; [z, flag, ~, it] = pcg(K, b, 1e-10, 5000, Minv); t = toc;
  fprintf('s=%g %-26s DCT-PCG flag %d it %4d %5.2fs | rel diff %.1e\n', sVal, cases{i,1}, flag, it, t, norm(z-zRef)/norm(zRef));
end
end
function r = dctn3(r), for k=1:3, p=[k 1:k-1 k+1:3]; r = ipermute(dct(permute(r,p)),p); end, end
function r = idctn3(r), for k=1:3, p=[k 1:k-1 k+1:3]; r = ipermute(idct(permute(r,p)),p); end, end
