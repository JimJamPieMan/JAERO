#include "fftwrapper.h"
#include <assert.h>

template<class T>
FFTWrapper<T>::FFTWrapper(int nfft, bool inverse,bool kissfft_scaling)
{
    this->nfft=nfft;
    fft.init(nfft);
    this->inverse=inverse;
    this->kissfft_scaling=kissfft_scaling;
}

template<class T>
FFTWrapper<T>::~FFTWrapper()
{
}

template<class T>
void FFTWrapper<T>::transform(const QVector< std::complex<T> > &in, QVector< std::complex<T> > &out)
{
    assert(in.size()==out.size());
    assert(in.size()==nfft);
    //plain copy through raw pointers (QVector::operator[] checks for detaching on every element)
    std::copy(in.constData(), in.constData()+in.size(), out.data());
    if(inverse)
    {
        //for inverse kiss fft doesn't match matlab ifft but the rest of JAERO expects the mucked up version of the inverse
        //so we have to scale the iff to match what is expected
        fft.ifft(out);
        if(kissfft_scaling)
        {
            std::complex<T> *o=out.data();
            const int n=out.size();
            for(int i=0;i<n;i++)o[i]*=(double)n;
        }
    }
    else fft.fft(out);
}

template class FFTWrapper<double>;
