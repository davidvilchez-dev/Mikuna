import { homeAssets } from '../home-assets'
import type { CategoryItem } from '../home-types'
import { FoodImage } from './FoodImage'

interface CategorySectionProps {
  categories: readonly CategoryItem[]
}

export function CategorySection({ categories }: CategorySectionProps) {
  return (
    <section id="categorias" className="category-section" aria-labelledby="titulo-categorias" data-testid="categories">
      <div className="content-shell">
        <h2 id="titulo-categorias" data-keep-clear>¿Qué se te antoja hoy?</h2>
        <div className="category-grid grid grid-cols-2 md:grid-cols-3 xl:grid-cols-6" data-testid="category-grid">
          {categories.map((category) => (
            <div key={category.id} className="category-card" data-action={'categoria-' + category.id}>
              <span className="category-picture">
                <FoodImage asset={homeAssets[category.imageId]} className="category-image" />
              </span>
              <span className="category-footer">
                <span id={'categoria-' + category.id} className="category-label" data-category-label data-keep-clear>{category.label}</span>
              </span>
            </div>
          ))}
        </div>
      </div>
    </section>
  )
}
