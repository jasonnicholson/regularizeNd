

## Thoughts as I am reading your response

> I wrote the plan to plan.md. Short answer: an exact fast solver is possible, but it isn’t an FFT or DCT. I checked this with prototype runs in MATLAB; nothing in source/ was changed.

* First thing is as you know, there are at least 8 boundary condition types that work with fftw. There are tricks as well.
* There are chebyshev grids as well that allow more freedom.
* What I am looking for is any way to use an fft. I can accepted that I could be wrong.


> That extra term stops the fit from extrapolating linearly past the data, which docs/theory_regularizer.md describes as a core property.

Yes, it is a core property.

The Python and Julia ports are not of prime importance to me. They can stay on the plan but we likely won't do anything in prep for them. We may not even implement that step. The best thing to put here "be ready for implementation someday. No implementation in python or Julia for now."

## Thoughts as I am reading your plan

Yes, you are right FDM is a really good fit. I need to learn FDM. FDM even fits some of my larger goals of writing some CFD. Let's not discuss the CFD part. I started in a different chat session a learning path for understanding FDM. You comment or hint at what I should do for that learning path but do not get side tracked about the learning path. I will address the learning path primarily in a different chat session.

What we need to do is systematically work through the plan over several chat session rounds over the course of multiple days. Likely, the session cache will be lost by the time I reply.

The more I see how the DCT would be involved, the more I am wondering if we even include it. I think am seeing that the value is low to include DCT unless the repeative problem I am solving is large, even in one axis. i.e. 1000 evenly space points in one dimension in a total dimensionality of [50 1000 70].

