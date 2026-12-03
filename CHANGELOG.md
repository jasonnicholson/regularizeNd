## **3.3.0**&emsp;<sub><sup>2026-12-03 ([063c8f1...31008ab](https://github.com/jasonnicholson/regularizeNd/compare/063c8f1584b0fc190aa6d9b0d7f15a2128f10b42...31008abd56e0ff2c50e5d76c3ebccbe8a1d8109e?diff=split))</sup></sub>

### Documentation

- Move the documentation to the furo theme and deploy it with ghp\-import ([800ff30](https://github.com/jasonnicholson/regularizeNd/commit/800ff308df5fc28f7ab15d75e550fc7a2cbe28ab))
- Use lsqConstrained in the constraint example and add a units example ([19943c5](https://github.com/jasonnicholson/regularizeNd/commit/19943c5908a87443454db0fb4103b4e9be8d328e))

### Features

- Add lsqConstrained, a sparse constrained least squares solver ([1b59cc3](https://github.com/jasonnicholson/regularizeNd/commit/1b59cc32d3cb319d6cc995df71a26349008e5875))

<br>

## **3.2.1**&emsp;<sub><sup>2026-04-17 ([f425791...9003bd2](https://github.com/jasonnicholson/regularizeNd/compare/f425791447686c4103abbfd05e524cc9aa15092c...9003bd2816200e3c038c8d9cd767bc3d77397daf?diff=split))</sup></sub>

### Documentation

- Updated the iterative solver example on my new desktop\. Better times by a factor of about 8 on the direct solvers\. IIterative solvers are only 20% faster\. ([d9a8834](https://github.com/jasonnicholson/regularizeNd/commit/d9a88344d027bd6bf9d1ab00910d55825d146750))
- Updated iterative sovler example after adding stride optimization\. ([4b8d95e](https://github.com/jasonnicholson/regularizeNd/commit/4b8d95ec5d9fe5678839c333f6dd9f95b5229390))
- Developer documentation updates ([2df5d30](https://github.com/jasonnicholson/regularizeNd/commit/2df5d301ff272433ef60aa2eb662f56384bf3e7f))
- Connecting to my tutorial series on my personal site\. ([9003bd2](https://github.com/jasonnicholson/regularizeNd/commit/9003bd2816200e3c038c8d9cd767bc3d77397daf))

### Performance improvements

- Stride order minimization Implemented stride order minimization\. This corresponds to internally sort the dimensions by number of points per dimension\. Smaller first\. Larger last\. This had 2\.7x increase in speed for the a07 example\. ([d9b29bd](https://github.com/jasonnicholson/regularizeNd/commit/d9b29bdb098526bb4843367ab202c63ff1ad2fca))

<br>

## **3.2.0**&emsp;<sub><sup>2026-03-29 ([69e9c9c...e6ecd1a](https://github.com/jasonnicholson/regularizeNd/compare/69e9c9c2df82a2bc850b098dad170e0c6ebf53ed...e6ecd1ac0fc28844b342f13de569604cb6887b0c?diff=split))</sup></sub>

### Documentation

- Moved video to YouTube, deleted fig file, and other updates for Examples/a06\_constraint\_and\_mapping\_example\.m\. ([ac59e53](https://github.com/jasonnicholson/regularizeNd/commit/ac59e532d30389ec75f2f8f376903b230b6c4c4e))
- Fixed the math\. Other minor documentation updates\. ([9f89ad4](https://github.com/jasonnicholson/regularizeNd/commit/9f89ad4cfb9e85e97fbf4b97857ce3c4b839a889))
- Added better iterative solver explanation\. ([da54caf](https://github.com/jasonnicholson/regularizeNd/commit/da54caf5b54328797d50230bb4eb756d58492ba0))
- Updated example names in documentation\. ([e6ecd1a](https://github.com/jasonnicholson/regularizeNd/commit/e6ecd1ac0fc28844b342f13de569604cb6887b0c))

### Features

- Updating the toolbox\_image\.png to use NASA scan data and then convert this to a regular grid\. ([19fc29d](https://github.com/jasonnicholson/regularizeNd/commit/19fc29d3f3d0bf72f1590e7b82dab78b778ca4d6))
- Updated toolbox image and first example to resolve Loihi seamount\. ([9914fe3](https://github.com/jasonnicholson/regularizeNd/commit/9914fe3288df3db5308d0780489d04ff06fc2142))

### refactor

- Renaming the 4th example\. ([2e9f498](https://github.com/jasonnicholson/regularizeNd/commit/2e9f4989adac9216d21282ef7f04cf087927818c))
- Renaming examples\. ([ac60cf8](https://github.com/jasonnicholson/regularizeNd/commit/ac60cf8a38b5aaa694c3302184baeae628e47f23))
- Organizing example data\. ([7896b4d](https://github.com/jasonnicholson/regularizeNd/commit/7896b4db68df8f111f89a231195247e631be8f2d))
- Renaming the a07 data file\. ([10ba4a5](https://github.com/jasonnicholson/regularizeNd/commit/10ba4a57bc25b7c2bbf66607e80455a57cca0b45))
- Now that I know pathology of iterative example is not precision related, reduce data to single make sense\. ([01e1d2f](https://github.com/jasonnicholson/regularizeNd/commit/01e1d2f6d906394967a0fcc4abf39b98a4a697b7))

<br>

## **3.1.0**&emsp;<sub><sup>2026-03-25 ([1a54a13...6589604](https://github.com/jasonnicholson/regularizeNd/compare/1a54a13f7eba5a87ea3d9d3d05cae7c424eda56d...658960485cd4fb87b61270f3e20e7345f0cb76f8?diff=split))</sup></sub>

### Documentation

- Developer guide was out of date with the part1 and part2 workflow\. ([1a54a13](https://github.com/jasonnicholson/regularizeNd/commit/1a54a13f7eba5a87ea3d9d3d05cae7c424eda56d))
- Fleshed out the theory of the regularizer\. ([801d893](https://github.com/jasonnicholson/regularizeNd/commit/801d893eaae2c0948eaab25cdb566c0114612e06))
- Added proper inspiration statement to Readme\. ([da8691b](https://github.com/jasonnicholson/regularizeNd/commit/da8691beb8ddbdccb3d0efefe4600b5da5b5684a))
- Updating Readme and toolbox\_image\. ([82d6e31](https://github.com/jasonnicholson/regularizeNd/commit/82d6e31013c879fb46156621d2f122c8f047cf8b))
- Renaming the examples to match to better track the coming tutorial series\. ([c8d9adb](https://github.com/jasonnicholson/regularizeNd/commit/c8d9adb39708d7a94bda4ba285675e1b1c288068))
- Reordering examples\. More to come\.\.\.\. ([6589604](https://github.com/jasonnicholson/regularizeNd/commit/658960485cd4fb87b61270f3e20e7345f0cb76f8))

### Features

- Adding Python, Julia, and VBA port of regularizeNd\. Adding better testing\. ([0340802](https://github.com/jasonnicholson/regularizeNd/commit/03408024e4009353f68e0daa214511638f0e2a74))
- Reorganizing m\-files so better test coverage is possible\. ([98bf3ad](https://github.com/jasonnicholson/regularizeNd/commit/98bf3adde0a475435ad40d747b37dfc14a9cdea6))
- Using a Loihi volcano data set as the first example\. ([35e6f6c](https://github.com/jasonnicholson/regularizeNd/commit/35e6f6c04012f08edeac85a38d1ba36d3bc7877f))

<br>

## **3.0.8**&emsp;<sub><sup>2026-03-13 ([4ea4425...c0fa1b4](https://github.com/jasonnicholson/regularizeNd/compare/4ea4425241f07e79567032b8d7f94eca37a87408...c0fa1b4d5d549130f6c80044365caac9ff4bdbc8?diff=split))</sup></sub>

### Bug Fixes

- Forgot to commit uv lock file\. ([4ea4425](https://github.com/jasonnicholson/regularizeNd/commit/4ea4425241f07e79567032b8d7f94eca37a87408))
- Updating base project files\. ([c01d007](https://github.com/jasonnicholson/regularizeNd/commit/c01d00784a05ebdb4eefaaa21bd8c5eaa890dc74))
- Working on updating project files\. ([37d6698](https://github.com/jasonnicholson/regularizeNd/commit/37d6698c5e88f86462efb85e6cdbb35e0a179893))

<br>

## **3.0.7**&emsp;<sub><sup>2026-03-08 ([070a7f6...070a7f6](https://github.com/jasonnicholson/regularizeNd/compare/070a7f680be6ff940b84c9c49d066e434dcdcc90...070a7f680be6ff940b84c9c49d066e434dcdcc90?diff=split))</sup></sub>

*no relevant changes*
<br>

## **3.0.6**&emsp;<sub><sup>2026-03-08 ([2502c85...a3f4770](https://github.com/jasonnicholson/regularizeNd/compare/2502c859c0b7e58e82b153dc5211f91dfb0cbc2f...a3f47700edd5c4177a5fc3e8dd3b6a04c9b7ac97?diff=split))</sup></sub>

### Bug Fixes

- Adding a small change so I can deploy to the next version\. ([a3f4770](https://github.com/jasonnicholson/regularizeNd/commit/a3f47700edd5c4177a5fc3e8dd3b6a04c9b7ac97))

<br>

## **3.0.5**&emsp;<sub><sup>2026-03-08 ([64add5b...9e11a8d](https://github.com/jasonnicholson/regularizeNd/compare/64add5bffb0a52467e01216f6521645cd78decec...9e11a8d6e30057766b329dd6606faccb7a20dbec?diff=split))</sup></sub>

### Documentation

- Moving the developer documentation to the Sphinx site\. ([edfc1c5](https://github.com/jasonnicholson/regularizeNd/commit/edfc1c526b26fe0c4e2eac698a29cd1dc9c9a1e7))
- Fixing documentation rendering issue with Theory of the Regularizer page\. ([919ea0c](https://github.com/jasonnicholson/regularizeNd/commit/919ea0c1d7231385a455308f2d21ecb428162980))

### Bug Fixes

- Documentation was not properly built before toolbox creation\. ([64a7cda](https://github.com/jasonnicholson/regularizeNd/commit/64a7cda53954c740247bfd1ef1145d1820b94b77))

<br>

## **3.0.5**&emsp;<sub><sup>2026-03-08 ([64add5b...63d618b](https://github.com/jasonnicholson/regularizeNd/compare/64add5bffb0a52467e01216f6521645cd78decec...63d618b6b519bc17d95cd39e54afd84f150bf8aa?diff=split))</sup></sub>

### Documentation

- Moving the developer documentation to the Sphinx site\. ([edfc1c5](https://github.com/jasonnicholson/regularizeNd/commit/edfc1c526b26fe0c4e2eac698a29cd1dc9c9a1e7))
- Fixing documentation rendering issue with Theory of the Regularizer page\. ([919ea0c](https://github.com/jasonnicholson/regularizeNd/commit/919ea0c1d7231385a455308f2d21ecb428162980))

### Bug Fixes

- Documentation was not properly built before toolbox creation\. ([64a7cda](https://github.com/jasonnicholson/regularizeNd/commit/64a7cda53954c740247bfd1ef1145d1820b94b77))

<br>

## **3.0.5**&emsp;<sub><sup>2026-03-08 ([64add5b...64a7cda](https://github.com/jasonnicholson/regularizeNd/compare/64add5bffb0a52467e01216f6521645cd78decec...64a7cda53954c740247bfd1ef1145d1820b94b77?diff=split))</sup></sub>

### Documentation

- Moving the developer documentation to the Sphinx site\. ([edfc1c5](https://github.com/jasonnicholson/regularizeNd/commit/edfc1c526b26fe0c4e2eac698a29cd1dc9c9a1e7))
- Fixing documentation rendering issue with Theory of the Regularizer page\. ([919ea0c](https://github.com/jasonnicholson/regularizeNd/commit/919ea0c1d7231385a455308f2d21ecb428162980))

### Bug Fixes

- Documentation was not properly built before toolbox creation\. ([64a7cda](https://github.com/jasonnicholson/regularizeNd/commit/64a7cda53954c740247bfd1ef1145d1820b94b77))

<br>

## **3.0.5**&emsp;<sub><sup>2026-03-08 ([64add5b...3b0d67a](https://github.com/jasonnicholson/regularizeNd/compare/64add5bffb0a52467e01216f6521645cd78decec...3b0d67ad66fcb02ead36b419e34c5e7fec62233e?diff=split))</sup></sub>

### Documentation

- Moving the developer documentation to the Sphinx site\. ([edfc1c5](https://github.com/jasonnicholson/regularizeNd/commit/edfc1c526b26fe0c4e2eac698a29cd1dc9c9a1e7))
- Fixing documentation rendering issue with Theory of the Regularizer page\. ([919ea0c](https://github.com/jasonnicholson/regularizeNd/commit/919ea0c1d7231385a455308f2d21ecb428162980))

<br>

## **3.0.4**&emsp;<sub><sup>2025-12-14 ([678908e...c972f78](https://github.com/jasonnicholson/regularizeNd/compare/678908e6f10fab9fece905f04924aabff2488951...c972f78f46be891e70348ac4edfed26f00a485de?diff=split))</sup></sub>

### Documentation

- setting up  sphinx ([153fe23](https://github.com/jasonnicholson/regularizeNd/commit/153fe23cbb5aa4f3741388f81212aeac77eb3246))
- readme updates ([c972f78](https://github.com/jasonnicholson/regularizeNd/commit/c972f78f46be891e70348ac4edfed26f00a485de))

<br>

## **3.0.3**&emsp;<sub><sup>2024-06-18 ([83bd288...83bd288](https://github.com/jasonnicholson/regularizeNd/compare/83bd28886f4727c45e5128e0a9b3d7609a191245...83bd28886f4727c45e5128e0a9b3d7609a191245?diff=split))</sup></sub>

### Documentation
* fixing examples that weren't working\. ([83bd288](https://github.com/jasonnicholson/regularizeNd/commit/83bd28886f4727c45e5128e0a9b3d7609a191245))

<br>

## **3.0.2**&emsp;<sub><sup>2024-06-15 ([28e436a...d389783](https://github.com/jasonnicholson/regularizeNd/compare/28e436a079c43b1b1a66cd2fa0a94e713ddd6b34...d389783b1cd9ed6b5c56fde3563f217ba6f2e570?diff=split))</sup></sub>

### Bug Fixes

- Fixed "File Not Found" issue on MathWorks file exchange by modifying \.prj file ([d389783](https://github.com/jasonnicholson/regularizeNd/commit/d389783b1cd9ed6b5c56fde3563f217ba6f2e570))

<br>

## **3.0.0**&emsp;<sub><sup>2024-06-15 ([2c7bbe7...d7c4b71](https://github.com/jasonnicholson/regularizeNd/compare/2c7bbe725a35b8902766c55cad2df02a904ba01b...d7c4b7171d58d237ca29dd8f6885a77513c2dca6?diff=split))</sup></sub>

### Documentation

- Update examples related to new regularizeNd interface ([061c25c](https://github.com/jasonnicholson/regularizeNd/commit/061c25cffc95bee90462859636c8ddbd24ef4890))
- updating documentation after interface update ([e6442d3](https://github.com/jasonnicholson/regularizeNd/commit/e6442d36f5cfaab6595e84efb5a2db896eeeea93))

### Features

- updating regularizeNd based on MATLAB language changes, targeting 2019b or newer ([4b516c5](https://github.com/jasonnicholson/regularizeNd/commit/4b516c5c4488fb24b940d2500e982fc3f5c20b28))

### Bug Fixes

- working on adding unit tests ([922e379](https://github.com/jasonnicholson/regularizeNd/commit/922e3794e29c6f6283ee52a286be8910127cd4a3))
- reorganized regularizeNd to use regularizeNdMatrices ([25159fe](https://github.com/jasonnicholson/regularizeNd/commit/25159fee740932e9e170e115f83bbc2acbd2bc55))


### BREAKING CHANGES
-  updating regularizeNd based on MATLAB language changes, targeting 2019b or newer ([4b516c5](https://github.com/jasonnicholson/regularizeNd/commit/4b516c5c4488fb24b940d2500e982fc3f5c20b28))
<br>

## **2.4.1**&emsp;<sub><sup>2023-04-05 ([50e4039...2f225a1](https://github.com/jasonnicholson/regularizeNd/compare/50e4039bb17d2d7988a8a46f4e759233cf6cb45e...2f225a105a9ba1d2b25397070be188e9326dfb43?diff=split))</sup></sub>

### Documentation
* Added some developer documentation ([50c096a](https://github.com/jasonnicholson/regularizeNd/commit/50c096af5a3b56551f0b94c4690a5f0cf77d6780))
* updated the developer documentation related to working with this repo ([3c6b367](https://github.com/jasonnicholson/regularizeNd/commit/3c6b3676ca814a6f0d24de59bb832073872af358))

<br>