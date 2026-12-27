# frozen_string_literal: true

require 'minitest/autorun'
require 'rack/test'
require_relative '../app'

class AppTest < Minitest::Test
  include Rack::Test::Methods

  def app
    App
  end

  def numerals_for(input, secret_mode: false)
    post '/numerals', input: input, secret_mode: secret_mode ? '1' : '0'
    assert last_response.ok?
    extract_captions(last_response.body)
  end

  def extract_captions(html)
    html.scan(%r{<figcaption>(\d+)</figcaption>}).flatten.map(&:to_i)
  end

  def test_simple_number
    assert_equal [1234], numerals_for('1234')
  end

  def test_single_zero
    assert_equal [0], numerals_for('0')
  end

  def test_max_value
    assert_equal [9999], numerals_for('9999')
  end

  def test_multiple_numbers_separated_by_space
    assert_equal [42, 99], numerals_for('42 99')
  end

  def test_multiple_numbers_separated_by_any_character
    assert_equal [1, 2, 3], numerals_for('1-2-3')
    assert_equal [100, 200], numerals_for('100/200')
  end

  def test_leading_zeros_become_individual_zeros
    assert_equal [0, 0, 0, 0], numerals_for('0000')
    assert_equal [0, 0, 0, 0, 0, 1000], numerals_for('000001000')
  end

  def test_zeros_as_separators
    assert_equal [0, 0, 0, 0, 0, 1000, 0, 0, 3222], numerals_for('000001000003222')
  end

  def test_trailing_zeros
    assert_equal [1000, 0, 0], numerals_for('100000')
    assert_equal [0, 0, 0, 0, 0, 1000, 0], numerals_for('0000010000')
  end

  def test_zeros_separate_chunks
    assert_equal [1234, 0, 5678], numerals_for('123405678')
  end

  def test_large_numbers_chunk_every_four_digits
    assert_equal [1234, 5678], numerals_for('12345678')
  end

  def test_secret_mode_hides_captions
    post '/numerals', input: '1234', secret_mode: '1'
    assert last_response.ok?
    refute_includes last_response.body, '<figcaption>'
  end

  def test_secret_mode_still_renders_figure
    post '/numerals', input: '1234', secret_mode: '1'
    assert last_response.ok?
    assert_includes last_response.body, '<img src="/svg/cistercian/1234.svg"'
    assert_includes last_response.body, '<figure'
  end

  def test_empty_input_shows_the_placeholder_as_examples
    get '/'
    assert_includes last_response.body, 'placeholder="42, 789, 9999"'
    assert_equal 3, last_response.body.scan('class="example"').count

    post '/numerals', input: '', system: 'basingstoke'
    assert_equal 3, last_response.body.scan('class="example"').count
    assert_includes last_response.body, '/svg/basingstoke/78.svg'
  end

  def test_typed_numbers_are_not_examples
    post '/numerals', input: '42'
    refute_includes last_response.body, 'class="example"'
  end

  def test_non_digit_input_returns_no_figures
    post '/numerals', input: 'abc'
    assert last_response.ok?
    refute_includes last_response.body, '<figure'
  end

  def test_renders_figure_for_each_numeral
    post '/numerals', input: '1 2 3'
    assert last_response.ok?
    assert_equal 3, last_response.body.scan('<figure').count
  end

  def test_figure_ids_are_sequential
    post '/numerals', input: '1 2 3'
    assert last_response.ok?
    assert_includes last_response.body, 'id="fig-0"'
    assert_includes last_response.body, 'id="fig-1"'
    assert_includes last_response.body, 'id="fig-2"'
  end

  def test_title_matches_system
    get '/'
    assert_includes last_response.body, '<title>Cistercian Numerals</title>'
    get '/?system=basingstoke'
    assert_includes last_response.body, '<title>Basingstoke Centesimals</title>'
  end

  def test_root_returns_html
    get '/'
    assert last_response.ok?
    assert_includes last_response.body, 'Cistercian Numerals'
  end

  def test_url_parameter_prefills_input
    get '/?n=1234'
    assert last_response.ok?
    assert_includes last_response.body, 'value="1234"'
  end

  def test_url_parameter_renders_numerals_on_initial_load
    get '/?n=42'
    assert last_response.ok?
    assert_includes last_response.body, '<figcaption>42</figcaption>'
    assert_includes last_response.body, '<img src="/svg/cistercian/42.svg"'
  end

  def test_url_parameter_handles_encoded_characters
    get '/?n=1%202%203'
    assert last_response.ok?
    assert_includes last_response.body, 'value="1 2 3"'
  end

  def test_post_returns_hx_replace_url_header
    post '/numerals', input: '1234'
    assert last_response.ok?
    assert_equal '/?n=1234', last_response.headers['HX-Replace-Url']
  end

  def test_post_empty_input_returns_root_url
    post '/numerals', input: ''
    assert last_response.ok?
    assert_equal '/', last_response.headers['HX-Replace-Url']
  end

  def test_post_encodes_special_characters_in_url
    post '/numerals', input: '1 2 3'
    assert last_response.ok?
    assert_equal '/?n=1+2+3', last_response.headers['HX-Replace-Url']
  end

  def test_cistercian_defaults_to_horizontal
    get '/?n=42'
    assert_includes last_response.body, 'value="horizontal" aria-label="Horizontal" checked'
  end

  def test_basingstoke_defaults_to_vertical
    get '/?n=42&system=basingstoke'
    assert_includes last_response.body, 'value="vertical" aria-label="Vertical" checked'
  end

  def test_orientation_parameter_overrides_default
    get '/?n=42&orientation=vertical'
    assert_includes last_response.body, 'value="vertical" aria-label="Vertical" checked'
    get '/?n=42&system=basingstoke&orientation=horizontal'
    assert_includes last_response.body, 'value="horizontal" aria-label="Horizontal" checked'
  end

  def test_url_omits_default_orientation
    post '/numerals', input: '42', orientation: 'horizontal'
    assert_equal '/?n=42', last_response.headers['HX-Replace-Url']
    post '/numerals', input: '42', system: 'basingstoke', orientation: 'vertical'
    assert_equal '/?n=42&system=basingstoke', last_response.headers['HX-Replace-Url']
  end

  def test_url_includes_non_default_orientation
    post '/numerals', input: '42', orientation: 'vertical'
    assert_equal '/?n=42&orientation=vertical', last_response.headers['HX-Replace-Url']
    post '/numerals', input: '42', system: 'basingstoke', orientation: 'horizontal'
    assert_equal '/?n=42&system=basingstoke&orientation=horizontal', last_response.headers['HX-Replace-Url']
  end

  def test_every_number_has_a_distinct_glyph
    assert_equal 10_000, (0..9999).map { |number| CistercianSVG.glyph_lines(number) }.uniq.size
    assert_equal 100, (0..99).map { |number| BasingstokeSVG.glyph_lines(number) }.uniq.size
  end

  def test_escapes_user_input
    injection = '1"><script>'

    get '/', n: injection, system: injection
    refute_includes last_response.body, injection
    assert_includes last_response.body, 'value="1&quot;&gt;&lt;script&gt;"'

    post '/numerals', input: injection, system: injection
    refute_includes last_response.body, '<script>'
  end

  def test_robots_txt
    get '/robots.txt'
    assert last_response.ok?
    assert_equal 'text/plain', last_response.content_type
    assert_includes last_response.body, 'User-agent: *'
    assert_includes last_response.body, 'Allow: /'
  end
end
