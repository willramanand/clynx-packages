// Unicode17 Alphabetic + Number and White_Space properties. Data license:
// third_party/unicode/LICENSE.txt; source identities: docs/unicode-data.json.
module text::unicode;
import text::unicode::data @public;
fn bool in_intervals(uint scalar, data::Interval[] ranges) @private
{
    sz low = 0; sz high = ranges.len;
    while (low < high)
    {
        sz mid = (low + high) / 2;
        if (scalar < ranges[mid].first) { high = mid; }
        else if (scalar > ranges[mid].last) { low = mid + 1; }
        else { return true; }
    }
    return false;
}
fn bool alphanumeric(uint scalar) => in_intervals(scalar, data::ALNUM);
fn bool whitespace(uint scalar) => in_intervals(scalar, data::SPACE);
