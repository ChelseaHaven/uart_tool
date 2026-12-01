#pragma once

#include <QPointF>
#include <QVector>
#include <algorithm>
#include <array>

namespace PlotHistory {
inline constexpr double DurationSeconds = 180.;
inline constexpr double MaxConnectedGapSeconds = 1.5;

// Sample intervals across the history so a short burst does not set the cadence.
inline double gapThreshold(const QVector<QPointF> &points) {
    constexpr double minimumGap=0.15;
    std::array<double,128> intervals;
    qsizetype count=0;
    const qsizetype stride=std::max<qsizetype>(1,(points.size()-1)/qsizetype(intervals.size()));
    for(qsizetype i=1;i<points.size() && count<qsizetype(intervals.size());i+=stride) {
        const double interval=points[i].x()-points[i-1].x();
        // Breaks in the line should not be mistaken for regular sampling intervals.
        if(interval>0. && interval<=MaxConnectedGapSeconds) intervals[count++]=interval;
    }
    if(count<3) return minimumGap;
    auto median=intervals.begin()+count/2;
    std::nth_element(intervals.begin(),median,intervals.begin()+count);
    return std::clamp(*median*5.,minimumGap,MaxConnectedGapSeconds);
}
}
